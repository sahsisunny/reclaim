import Foundation
import Observation
import PlatformAbstraction
import RulesEngine
import ScannerCore
import ReclaimPlatformMacOS
import UserNotifications
import WidgetKit

/// Manages low-disk space alerts (`MH-2`) and scheduled background hotspot scans (`MH-3`).
@MainActor
@Observable
final class MonitoringManager {
    nonisolated static let lowDiskCategoryID = "LOW_DISK_SPACE"
    nonisolated static let reviewSuggestionsActionID = "REVIEW_SUGGESTIONS"
    nonisolated static let schedulerIdentifier = "com.sunnysahsi.reclaim.quickscan"

    var lowDiskNotificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(lowDiskNotificationsEnabled, forKey: Keys.lowDiskEnabled)
            if lowDiskNotificationsEnabled {
                Task { [weak self] in
                    _ = await self?.requestNotificationAuthorization()
                }
            }
        }
    }

    var lowDiskThresholdGB: Int {
        didSet {
            let clamped = max(1, min(500, lowDiskThresholdGB))
            if clamped != lowDiskThresholdGB {
                lowDiskThresholdGB = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.lowDiskThresholdGB)
        }
    }

    var scheduledQuickScanEnabled: Bool {
        didSet {
            UserDefaults.standard.set(scheduledQuickScanEnabled, forKey: Keys.scheduledScanEnabled)
            rescheduleBackgroundScans()
        }
    }

    var scanIntervalHours: Int {
        didSet {
            let clamped = max(1, min(168, scanIntervalHours))
            if clamped != scanIntervalHours {
                scanIntervalHours = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.scanIntervalHours)
            rescheduleBackgroundScans()
        }
    }

    var lastScheduledScanAt: Date? {
        didSet {
            if let lastScheduledScanAt {
                UserDefaults.standard.set(lastScheduledScanAt.timeIntervalSince1970, forKey: Keys.lastScheduledScanAt)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.lastScheduledScanAt)
            }
        }
    }

    var lastQuickScanReclaimableBytes: UInt64 {
        didSet {
            UserDefaults.standard.set(Double(lastQuickScanReclaimableBytes), forKey: Keys.lastQuickScanReclaimableBytes)
        }
    }

    var isRunningQuickScan: Bool = false
    var notificationStatusNote: String?
    var lastAlertTriggeredAt: Date?

    var isBundledApp: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    private var scheduler: NSBackgroundActivityScheduler?
    private var foregroundTimerTask: Task<Void, Never>?
    private var notificationDelegate: ReclaimNotificationDelegate?
    private var quickScanHandler: (@MainActor () async -> Void)?

    private enum Keys {
        static let lowDiskEnabled = "reclaim.monitoring.lowDiskEnabled"
        static let lowDiskThresholdGB = "reclaim.monitoring.lowDiskThresholdGB"
        static let scheduledScanEnabled = "reclaim.monitoring.scheduledScanEnabled"
        static let scanIntervalHours = "reclaim.monitoring.scanIntervalHours"
        static let lastScheduledScanAt = "reclaim.monitoring.lastScheduledScanAt"
        static let lastQuickScanReclaimableBytes = "reclaim.monitoring.lastQuickScanReclaimableBytes"
    }

    init() {
        let defaults = UserDefaults.standard
        self.lowDiskNotificationsEnabled = defaults.bool(forKey: Keys.lowDiskEnabled)
        let storedThreshold = defaults.integer(forKey: Keys.lowDiskThresholdGB)
        self.lowDiskThresholdGB = storedThreshold > 0 ? max(1, min(500, storedThreshold)) : 20
        self.scheduledQuickScanEnabled = defaults.bool(forKey: Keys.scheduledScanEnabled)
        let storedInterval = defaults.integer(forKey: Keys.scanIntervalHours)
        self.scanIntervalHours = storedInterval > 0 ? max(1, min(168, storedInterval)) : 24

        let ts = defaults.double(forKey: Keys.lastScheduledScanAt)
        self.lastScheduledScanAt = ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        let savedBytes = defaults.double(forKey: Keys.lastQuickScanReclaimableBytes)
        self.lastQuickScanReclaimableBytes = savedBytes > 0 ? UInt64(savedBytes) : 0
    }

    func configure(
        onReviewSuggestions: @escaping @MainActor () -> Void,
        onScheduledQuickScan: @escaping @MainActor () async -> Void
    ) {
        self.quickScanHandler = onScheduledQuickScan

        if Bundle.main.bundleIdentifier != nil {
            let delegate = ReclaimNotificationDelegate(onReviewSuggestions: onReviewSuggestions)
            self.notificationDelegate = delegate

            let center = UNUserNotificationCenter.current()
            center.delegate = delegate

            let reviewAction = UNNotificationAction(
                identifier: Self.reviewSuggestionsActionID,
                title: "Review Suggestions",
                options: [.foreground]
            )
            let category = UNNotificationCategory(
                identifier: Self.lowDiskCategoryID,
                actions: [reviewAction],
                intentIdentifiers: [],
                options: []
            )
            center.setNotificationCategories([category])
            notificationStatusNote = "Notifications ready (Reclaim.app bundle detected)"
        } else {
            notificationStatusNote = "Running unbundled — macOS Notification Center requires build/Reclaim.app"
        }

        rescheduleBackgroundScans()
    }

    func requestNotificationAuthorization() async -> Bool {
        guard Bundle.main.bundleIdentifier != nil else {
            notificationStatusNote = "Notification Center requires running from Reclaim.app bundle."
            return false
        }
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge]
            )
            notificationStatusNote = granted
                ? "Low-disk notifications authorized."
                : "Notifications denied in System Settings → Notifications."
            return granted
        } catch {
            notificationStatusNote = "Notification authorization error: \(error.localizedDescription)"
            return false
        }
    }

    /// Checks startup volume free space against `lowDiskThresholdGB` and dispatches a local notification if needed.
    @discardableResult
    func checkLowDiskAndNotify(
        volume: VolumeInfo?,
        reclaimableBytes: UInt64,
        force: Bool = false
    ) async -> String {
        guard let volume else {
            return "No startup volume information available."
        }

        let thresholdBytes = UInt64(max(1, lowDiskThresholdGB)) * 1_000_000_000
        let isBelowThreshold = volume.availableBytes < thresholdBytes

        if !force {
            guard lowDiskNotificationsEnabled else {
                return "Low-disk notifications are disabled."
            }
            guard isBelowThreshold else {
                return "Free space is above the \(lowDiskThresholdGB) GB threshold."
            }
            if let lastAlertTriggeredAt,
               Date().timeIntervalSince(lastAlertTriggeredAt) < 6 * 3600 {
                return "Low-disk alert already sent recently."
            }
        }

        let freeFormatted = ByteCountFormatter.string(
            fromByteCount: Int64(clamping: volume.availableBytes),
            countStyle: .decimal
        )
        let reclaimFormatted = ByteCountFormatter.string(
            fromByteCount: Int64(clamping: reclaimableBytes),
            countStyle: .decimal
        )

        let bodyText: String
        if reclaimableBytes > 0 {
            bodyText = "\(volume.name) has \(freeFormatted) free (below \(lowDiskThresholdGB) GB). Reclaim found \(reclaimFormatted) of safe reclaimable items."
        } else {
            bodyText = "\(volume.name) has \(freeFormatted) free (below your \(lowDiskThresholdGB) GB alert threshold). Open Reclaim to review storage."
        }

        guard Bundle.main.bundleIdentifier != nil else {
            lastAlertTriggeredAt = Date()
            notificationStatusNote = "Alert preview (unbundled): \(bodyText)"
            return "Previewed low-disk alert (run Reclaim.app bundle for Notification Center delivery): \(bodyText)"
        }

        let granted = await requestNotificationAuthorization()
        guard granted else {
            return notificationStatusNote ?? "Notifications are not authorized."
        }

        let content = UNMutableNotificationContent()
        content.title = force ? "Reclaim Low-Disk Alert (Test)" : "Low Disk Space on \(volume.name)"
        content.body = bodyText
        content.sound = .default
        content.categoryIdentifier = Self.lowDiskCategoryID

        let request = UNNotificationRequest(
            identifier: "reclaim.lowdisk.\(force ? UUID().uuidString : "active")",
            content: content,
            trigger: nil
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
            lastAlertTriggeredAt = Date()
            notificationStatusNote = "Sent low-disk notification at \(Date().formatted(date: .omitted, time: .shortened))."
            return "Sent low-disk notification."
        } catch {
            notificationStatusNote = "Failed to deliver notification: \(error.localizedDescription)"
            return "Notification failed: \(error.localizedDescription)"
        }
    }

    /// Runs a lightweight scan over common macOS cleanup hotspots (`~/Library/Caches`, `~/Downloads`, `~/Library/Developer`, `~/.Trash`).
    func runQuickScan(
        fileSystem: any FileSystemProvider,
        volumeProvider: any VolumeInfoProvider,
        ruleEvaluator: RuleEvaluator,
        ignoredPaths: Set<String>,
        exclusions: [String],
        widgetStore: WidgetSnapshotStore
    ) async -> UInt64 {
        guard !isRunningQuickScan else { return lastQuickScanReclaimableBytes }
        isRunningQuickScan = true
        defer { isRunningQuickScan = false }

        let home = fileSystem.homeDirectoryPath
        let hotspots = [
            "\(home)/Library/Caches",
            "\(home)/Downloads",
            "\(home)/Library/Developer",
            "\(home)/.Trash"
        ]

        let scanner = DiskScanner(fileSystem: fileSystem)

        let totalSafeBytes: UInt64 = await Task.detached(priority: .utility) {
            var seenSafePaths: Set<String> = []
            var safeSum: UInt64 = 0

            for root in hotspots where fileSystem.exists(at: root) {
                if Task.isCancelled { break }
                let config = ScanConfiguration(
                    rootPath: root,
                    skipOtherMounts: true,
                    exclusions: exclusions,
                    expandPackages: true,
                    maxConcurrency: 2,
                    qos: .background,
                    partialTreeInterval: 5.0
                )
                guard let tree = try? await scanner.scan(configuration: config) else {
                    continue
                }
                let eval = ruleEvaluator.evaluate(
                    tree: tree,
                    ignoredRuleIDs: [],
                    ignoredPaths: ignoredPaths
                )
                for suggestion in eval.suggestions where suggestion.rule.riskLevel == .safe {
                    for item in suggestion.items where seenSafePaths.insert(item.path).inserted {
                        safeSum &+= item.allocatedSize
                    }
                }
            }
            return safeSum
        }.value

        lastScheduledScanAt = Date()
        lastQuickScanReclaimableBytes = totalSafeBytes

        let volumes = (try? volumeProvider.listVolumes()) ?? []
        let startup = volumes.first(where: { $0.isStartupVolume })
            ?? volumes.first(where: { $0.mountPath == "/" })
            ?? volumes.first

        _ = widgetStore.refreshFromVolumeProvider(volumeProvider, safeReclaimableBytes: totalSafeBytes)
        if Bundle.main.bundleIdentifier != nil {
            WidgetCenter.shared.reloadAllTimelines()
        }

        if lowDiskNotificationsEnabled {
            _ = await checkLowDiskAndNotify(volume: startup, reclaimableBytes: totalSafeBytes, force: false)
        }

        return totalSafeBytes
    }

    func rescheduleBackgroundScans() {
        scheduler?.invalidate()
        scheduler = nil
        foregroundTimerTask?.cancel()
        foregroundTimerTask = nil

        guard scheduledQuickScanEnabled else { return }

        let intervalSeconds = TimeInterval(max(1, scanIntervalHours) * 3600)

        let bg = NSBackgroundActivityScheduler(identifier: Self.schedulerIdentifier)
        bg.repeats = true
        bg.interval = intervalSeconds
        bg.qualityOfService = .utility
        bg.schedule { [weak self] completion in
            Task { @MainActor [weak self] in
                guard let self else {
                    completion(.finished)
                    return
                }
                await self.quickScanHandler?()
                completion(.finished)
            }
        }
        self.scheduler = bg

        // Foreground safety timer so scheduled quick scans also run while Reclaim stays open.
        foregroundTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                if Task.isCancelled { break }
                guard let self, self.scheduledQuickScanEnabled else { continue }
                let due: Bool
                if let last = self.lastScheduledScanAt {
                    due = Date().timeIntervalSince(last) >= intervalSeconds
                } else {
                    due = true
                }
                if due {
                    await self.quickScanHandler?()
                }
            }
        }
    }
}

private final class ReclaimNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private let onReviewSuggestions: @MainActor () -> Void

    init(onReviewSuggestions: @escaping @MainActor () -> Void) {
        self.onReviewSuggestions = onReviewSuggestions
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == MonitoringManager.reviewSuggestionsActionID ||
            response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run {
                onReviewSuggestions()
            }
        }
    }
}
