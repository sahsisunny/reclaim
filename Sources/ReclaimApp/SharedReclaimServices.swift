import AppKit
import CleanupPlanner
import Foundation
import Observation
import PlatformAbstraction
import RulesEngine
import ScannerCore
import ReclaimPlatformMacOS
import Snapshots
import SwiftUI
import WidgetKit

/// Launch payload passed when opening a new Reclaim window or tab (`NV-12`).
struct WindowLaunchContext: Codable, Hashable, Sendable {
    let id: UUID
    let initialPath: String?

    init(id: UUID = UUID(), initialPath: String? = nil) {
        self.id = id
        self.initialPath = initialPath
    }
}

/// Shared application-wide services, preferences, collector basket, rules, and monitoring.
@MainActor
@Observable
final class SharedReclaimServices {
    // Platform & Core Services
    let fileSystem: MacOSFileSystemProvider
    let trashProvider: MacOSTrashProvider
    let volumeProvider: MacOSVolumeInfoProvider
    let permissionsProvider: MacOSPermissionsProvider
    let scanner: DiskScanner
    let collectorManager: CollectorManager
    let snapshotStore: SnapshotStore
    let monitoringManager: MonitoringManager
    let rulePackUpdater: RulePackUpdater
    let signatureProvider: MacOSSignatureProvider
    let imageHashProvider: MacOSImageHashProvider
    let aiExplainer: MacOSOnDeviceAIExplainer
    let privilegedHelperClient: MacOSPrivilegedHelperClient
    let widgetSnapshotStore: WidgetSnapshotStore

    // Shared Rule Pack & Evaluator
    var rulePack: RulePack
    var rulePackSignatureStatus: RulePackSignatureStatus
    var ruleEvaluator: RuleEvaluator
    var rulePackStatusMessage: String?
    var rulePackFeedURLString: String {
        didSet { UserDefaults.standard.set(rulePackFeedURLString, forKey: Keys.rulePackFeedURL) }
    }
    var isUpdatingRulePack: Bool = false

    // Persisted User Settings
    var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }
    var appearanceMode: AppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: Keys.appearanceMode) }
    }
    var sizeUnitStyle: SizeUnitStyle {
        didSet { UserDefaults.standard.set(sizeUnitStyle.rawValue, forKey: Keys.sizeUnitStyle) }
    }
    var colorPalette: ColorPaletteMode {
        didSet { UserDefaults.standard.set(colorPalette.rawValue, forKey: Keys.colorPalette) }
    }
    var appLanguage: AppLanguage {
        didSet { UserDefaults.standard.set(appLanguage.rawValue, forKey: Keys.appLanguage) }
    }
    var scanResourceMode: ScanResourceMode {
        didSet { UserDefaults.standard.set(scanResourceMode.rawValue, forKey: Keys.scanResourceMode) }
    }
    var customMaxConcurrency: Int {
        didSet {
            let maxCores = max(1, ProcessInfo.processInfo.activeProcessorCount)
            let clamped = max(1, min(maxCores, customMaxConcurrency))
            if clamped != customMaxConcurrency {
                customMaxConcurrency = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.customMaxConcurrency)
        }
    }
    var customScanQoS: ScanQoS {
        didSet { UserDefaults.standard.set(customScanQoS.rawValue, forKey: Keys.customScanQoS) }
    }
    var customLiveMapMode: LiveMapRefreshMode {
        didSet { UserDefaults.standard.set(customLiveMapMode.rawValue, forKey: Keys.customLiveMapMode) }
    }
    var autoScanOnLaunch: Bool {
        didSet { UserDefaults.standard.set(autoScanOnLaunch, forKey: Keys.autoScanOnLaunch) }
    }
    var largeFileThresholdMB: Int {
        didSet {
            let clamped = max(10, largeFileThresholdMB)
            if clamped != largeFileThresholdMB {
                largeFileThresholdMB = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.largeFileThresholdMB)
            notifyInsightsChanged()
        }
    }
    var oldFileThresholdDays: Int {
        didSet {
            let clamped = max(7, oldFileThresholdDays)
            if clamped != oldFileThresholdDays {
                oldFileThresholdDays = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.oldFileThresholdDays)
            notifyInsightsChanged()
        }
    }
    var exclusions: [String] {
        didSet { UserDefaults.standard.set(exclusions, forKey: Keys.exclusions) }
    }

    // Volumes, Permissions & Saved Scans
    var volumes: [VolumeInfo] = []
    var fdaStatus: FDAStatus = .unknown
    var localSnapshots: [LocalSnapshotInfo] = []
    var savedScans: [SavedScanMetadata] = []

    // Collector State (mirrored from CollectorManager actor)
    var collectorItems: [CollectorItem] = []
    var collectorTotalBytes: UInt64 = 0
    var ignoredPaths: Set<String> = []
    var lastCleanupResult: CleanupExecutionResult?
    var lastUndoResult: UndoResult?
    var actionLog: [ActionLogEntry] = []

    // Privileged Helper (`ON-4`)
    var privilegedHelperStatus: PrivilegedHelperStatus = .notInstalled
    var privilegedHelperMessage: String?

    // Appcast Updates (`6.9`)
    var updateChannel: UpdateChannel {
        didSet { UserDefaults.standard.set(updateChannel.rawValue, forKey: Keys.updateChannel) }
    }
    var appcastURLString: String {
        didSet { UserDefaults.standard.set(appcastURLString, forKey: Keys.appcastURL) }
    }
    var latestUpdateInfo: AppUpdateInfo?
    var updateCheckMessage: String?
    var isCheckingForUpdates: Bool = false

    // Shared Savings Readout (for Menu Bar & WidgetKit)
    var latestSafeReclaimableBytes: UInt64 = 0

    // Window coordination callbacks (must NOT be @Observable so registering a window never invalidates SwiftUI scenes)
    @ObservationIgnored var windowInsightsCallbacks: [UUID: @MainActor () -> Void] = [:]
    @ObservationIgnored var onOpenSmartReviewFromNotification: (@MainActor () -> Void)?
    @ObservationIgnored private var pendingAutoScanWindowIDs: Set<UUID> = []

    @ObservationIgnored private var hasBootstrapped = false

    func makeNewWindowContext(initialPath: String? = nil, autoScan: Bool = false) -> WindowLaunchContext {
        let context = WindowLaunchContext(initialPath: initialPath)
        if autoScan, initialPath != nil {
            pendingAutoScanWindowIDs.insert(context.id)
        }
        return context
    }

    func consumeAutoScanFlag(for windowContextID: UUID) -> Bool {
        pendingAutoScanWindowIDs.remove(windowContextID) != nil
    }

    private enum Keys {
        static let hasCompletedOnboarding = "reclaim.hasCompletedOnboarding"
        static let appearanceMode = "reclaim.appearanceMode"
        static let sizeUnitStyle = "reclaim.sizeUnitStyle"
        static let colorPalette = "reclaim.colorPalette"
        static let appLanguage = "reclaim.appLanguage"
        static let scanResourceMode = "reclaim.scanResourceMode"
        static let customMaxConcurrency = "reclaim.scanResource.customMaxConcurrency"
        static let customScanQoS = "reclaim.scanResource.customQoS"
        static let customLiveMapMode = "reclaim.scanResource.customLiveMapMode"
        static let autoScanOnLaunch = "reclaim.autoScanOnLaunch"
        static let largeFileThresholdMB = "reclaim.largeFileThresholdMB"
        static let oldFileThresholdDays = "reclaim.oldFileThresholdDays"
        static let exclusions = "reclaim.exclusions"
        static let updateChannel = "reclaim.updates.channel"
        static let appcastURL = "reclaim.updates.appcastURL"
        static let rulePackFeedURL = "reclaim.rules.feedURL"
    }

    static let defaultAppcastURLString = "https://reclaim.sunnysahsi.com/appcast.xml"
    static let releaseAppcastURLString = "https://github.com/sahsisunny/reclaim/releases/latest/download/appcast.xml"
    static let defaultRulePackFeedURLString = "https://reclaim.sunnysahsi.com/rules/latest.json"
    static let releaseRulePackURLString = "https://github.com/sahsisunny/reclaim/releases/latest/download/rules.json"

    init() {
        let fs = MacOSFileSystemProvider()
        self.fileSystem = fs
        self.trashProvider = MacOSTrashProvider()
        self.volumeProvider = MacOSVolumeInfoProvider()
        self.permissionsProvider = MacOSPermissionsProvider(homeDirectoryPath: fs.homeDirectoryPath)
        self.scanner = DiskScanner(fileSystem: fs)

        let appSupportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Reclaim", isDirectory: true)
        self.collectorManager = CollectorManager(safetyGuard: SafetyGuard(), storageDirectory: appSupportDir)
        self.snapshotStore = SnapshotStore(
            storageDirectory: appSupportDir?.appendingPathComponent("Snapshots", isDirectory: true)
        )
        self.monitoringManager = MonitoringManager()
        self.rulePackUpdater = RulePackUpdater()
        self.signatureProvider = MacOSSignatureProvider()
        self.imageHashProvider = MacOSImageHashProvider()
        self.aiExplainer = MacOSOnDeviceAIExplainer()
        self.privilegedHelperClient = MacOSPrivilegedHelperClient()
        self.widgetSnapshotStore = WidgetSnapshotStore()

        let initialPack = RulePackLoader.defaultBuiltInPack()
        self.rulePack = initialPack
        self.rulePackSignatureStatus = RulePackSignatureVerifier.verify(initialPack, using: signatureProvider)
        self.ruleEvaluator = RuleEvaluator(rulePack: initialPack, fileSystem: fs)

        let defaults = UserDefaults.standard
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)

        if let rawAppearance = defaults.string(forKey: Keys.appearanceMode),
           let mode = AppearanceMode(rawValue: rawAppearance) {
            self.appearanceMode = mode
        } else {
            self.appearanceMode = .system
        }

        if let rawUnits = defaults.string(forKey: Keys.sizeUnitStyle),
           let units = SizeUnitStyle(rawValue: rawUnits) {
            self.sizeUnitStyle = units
        } else {
            self.sizeUnitStyle = .decimal
        }

        if let rawPalette = defaults.string(forKey: Keys.colorPalette),
           let palette = ColorPaletteMode(rawValue: rawPalette) {
            self.colorPalette = palette
        } else {
            self.colorPalette = .standard
        }

        if let rawLang = defaults.string(forKey: Keys.appLanguage),
           let lang = AppLanguage(rawValue: rawLang) {
            self.appLanguage = lang
        } else {
            self.appLanguage = .system
        }

        if let rawResource = defaults.string(forKey: Keys.scanResourceMode),
           let resourceMode = ScanResourceMode(rawValue: rawResource) {
            self.scanResourceMode = resourceMode
        } else {
            self.scanResourceMode = .balanced
        }

        let maxCores = max(1, ProcessInfo.processInfo.activeProcessorCount)
        let storedThreads = defaults.integer(forKey: Keys.customMaxConcurrency)
        self.customMaxConcurrency = storedThreads > 0 ? max(1, min(maxCores, storedThreads)) : max(2, min(4, maxCores / 2))

        if let rawQoS = defaults.string(forKey: Keys.customScanQoS),
           let qos = ScanQoS(rawValue: rawQoS) {
            self.customScanQoS = qos
        } else {
            self.customScanQoS = .utility
        }

        if let rawLiveMap = defaults.string(forKey: Keys.customLiveMapMode),
           let liveMap = LiveMapRefreshMode(rawValue: rawLiveMap) {
            self.customLiveMapMode = liveMap
        } else {
            self.customLiveMapMode = .balanced15s
        }

        self.autoScanOnLaunch = defaults.bool(forKey: Keys.autoScanOnLaunch)

        let storedLarge = defaults.integer(forKey: Keys.largeFileThresholdMB)
        self.largeFileThresholdMB = storedLarge > 0 ? storedLarge : 500

        let storedOld = defaults.integer(forKey: Keys.oldFileThresholdDays)
        self.oldFileThresholdDays = storedOld > 0 ? storedOld : 180

        self.exclusions = defaults.stringArray(forKey: Keys.exclusions) ?? []

        if let rawChannel = defaults.string(forKey: Keys.updateChannel),
           let channel = UpdateChannel(rawValue: rawChannel) {
            self.updateChannel = channel
        } else {
            self.updateChannel = .stable
        }

        let storedAppcast = defaults.string(forKey: Keys.appcastURL)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appcastURLString = (storedAppcast?.isEmpty == false) ? storedAppcast! : Self.defaultAppcastURLString

        let storedFeed = defaults.string(forKey: Keys.rulePackFeedURL)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.rulePackFeedURLString = (storedFeed?.isEmpty == false) ? storedFeed! : Self.defaultRulePackFeedURLString

        self.latestSafeReclaimableBytes = monitoringManager.lastQuickScanReclaimableBytes

        Task { [weak self] in
            await self?.bootstrapIfNeeded()
        }
    }

    func bootstrapIfNeeded() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true

        monitoringManager.configure(
            onReviewSuggestions: { [weak self] in
                self?.onOpenSmartReviewFromNotification?()
            },
            onScheduledQuickScan: { [weak self] in
                guard let self else { return }
                _ = await self.runQuickScanNow()
            }
        )

        await refreshActiveRulePack()
        await refreshPrivilegedHelperStatus()
        await refreshVolumesAndPermissions()
        await syncCollectorState()
        await refreshSavedScans()
        updateWidgetSnapshot(safeReclaimableBytes: nil)
    }

    var effectiveMaxConcurrency: Int {
        switch scanResourceMode {
        case .lowImpact, .balanced, .fast:
            scanResourceMode.maxConcurrency
        case .custom:
            customMaxConcurrency
        }
    }

    var effectiveScanQoS: ScanQoS {
        switch scanResourceMode {
        case .lowImpact, .balanced, .fast:
            scanResourceMode.qos
        case .custom:
            customScanQoS
        }
    }

    var effectiveEmitPartialTrees: Bool {
        switch scanResourceMode {
        case .lowImpact, .balanced, .fast:
            true
        case .custom:
            customLiveMapMode.emitPartialTrees
        }
    }

    var effectivePartialTreeInterval: TimeInterval {
        switch scanResourceMode {
        case .lowImpact, .balanced, .fast:
            scanResourceMode.partialTreeInterval
        case .custom:
            customLiveMapMode.intervalSeconds
        }
    }

    var startupVolume: VolumeInfo? {
        volumes.first(where: { $0.isStartupVolume }) ?? volumes.first(where: { $0.mountPath == "/" }) ?? volumes.first
    }

    var menuBarSafeSavingsBytes: UInt64 {
        max(latestSafeReclaimableBytes, monitoringManager.lastQuickScanReclaimableBytes)
    }

    func notifyInsightsChanged() {
        for callback in windowInsightsCallbacks.values {
            callback()
        }
    }

    // MARK: - Volumes, Collector & Snapshots

    func refreshVolumesAndPermissions() async {
        let volProvider = self.volumeProvider
        let permProvider = self.permissionsProvider

        let result = await Task.detached(priority: .userInitiated) {
            let vols = (try? volProvider.listVolumes()) ?? []
            let fda = permProvider.fullDiskAccessStatus()
            let rootMount = vols.first(where: { $0.isStartupVolume })?.mountPath ?? "/"
            let snaps = (try? await volProvider.listLocalSnapshots(for: rootMount)) ?? []
            return (vols, fda, snaps)
        }.value

        self.volumes = result.0
        self.fdaStatus = result.1
        self.localSnapshots = result.2

        updateWidgetSnapshot(safeReclaimableBytes: nil)

        if monitoringManager.lowDiskNotificationsEnabled {
            _ = await monitoringManager.checkLowDiskAndNotify(
                volume: startupVolume,
                reclaimableBytes: menuBarSafeSavingsBytes,
                force: false
            )
        }
    }

    func syncCollectorState() async {
        let items = await collectorManager.items
        let total = await collectorManager.totalSelectedBytes
        let ignored = await collectorManager.ignoredPaths
        let log = await collectorManager.actionLog
        self.collectorItems = items
        self.collectorTotalBytes = total
        self.ignoredPaths = ignored
        self.actionLog = log
    }

    func refreshSavedScans() async {
        do {
            let list = try await snapshotStore.listSnapshots()
            self.savedScans = list
        } catch {
            self.savedScans = []
        }
    }

    // MARK: - Widget Snapshot & Monitoring (`MH-2`, `MH-3`)

    func updateWidgetSnapshot(safeReclaimableBytes: UInt64?) {
        if let safeReclaimableBytes {
            latestSafeReclaimableBytes = safeReclaimableBytes
        }
        let effectiveSafe = safeReclaimableBytes ?? menuBarSafeSavingsBytes
        if let startup = startupVolume {
            let snapshot = WidgetStorageSnapshot(
                volume: startup,
                safeReclaimableBytes: effectiveSafe,
                updatedAt: Date()
            )
            try? widgetSnapshotStore.save(snapshot)
        } else {
            _ = widgetSnapshotStore.refreshFromVolumeProvider(volumeProvider, safeReclaimableBytes: effectiveSafe)
        }
        if Bundle.main.bundleIdentifier != nil {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    @discardableResult
    func runQuickScanNow() async -> UInt64 {
        let safeBytes = await monitoringManager.runQuickScan(
            fileSystem: fileSystem,
            volumeProvider: volumeProvider,
            ruleEvaluator: ruleEvaluator,
            ignoredPaths: ignoredPaths,
            exclusions: exclusions,
            widgetStore: widgetSnapshotStore
        )
        latestSafeReclaimableBytes = safeBytes
        return safeBytes
    }

    @discardableResult
    func testLowDiskNotification() async -> String {
        await refreshVolumesAndPermissions()
        return await monitoringManager.checkLowDiskAndNotify(
            volume: startupVolume,
            reclaimableBytes: menuBarSafeSavingsBytes,
            force: true
        )
    }

    // MARK: - Signed Rule Packs (`CR-7`)

    func refreshActiveRulePack() async {
        let (pack, status) = await rulePackUpdater.loadActiveRulePack(signatureProvider: signatureProvider)
        self.rulePack = pack
        self.rulePackSignatureStatus = status
        self.ruleEvaluator = RuleEvaluator(rulePack: pack, fileSystem: fileSystem)
        notifyInsightsChanged()
    }

    func importRulePack(from url: URL) async -> String {
        isUpdatingRulePack = true
        defer { isUpdatingRulePack = false }
        do {
            let data = try Data(contentsOf: url)
            let result = try await rulePackUpdater.importRulePack(
                data: data,
                signatureProvider: signatureProvider,
                requireValidSignature: true
            )
            self.rulePack = result.pack
            self.rulePackSignatureStatus = result.signatureStatus
            self.ruleEvaluator = RuleEvaluator(rulePack: result.pack, fileSystem: fileSystem)
            self.rulePackStatusMessage = result.message
            notifyInsightsChanged()
            return result.message
        } catch {
            let msg = error.localizedDescription
            self.rulePackStatusMessage = msg
            return msg
        }
    }

    func resetRulePackFeedURL() {
        rulePackFeedURLString = Self.defaultRulePackFeedURLString
        rulePackStatusMessage = nil
    }

    func fetchRulePackUpdates() async -> String {
        let trimmed = rulePackFeedURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let primaryURL = URL(string: trimmed),
              let scheme = primaryURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http" || scheme == "file" else {
            let msg = "Enter a valid Rule Pack URL."
            rulePackStatusMessage = msg
            return msg
        }

        isUpdatingRulePack = true
        defer { isUpdatingRulePack = false }
        do {
            let result: RulePackUpdateResult
            do {
                result = try await rulePackUpdater.fetchRulePack(
                    from: primaryURL,
                    signatureProvider: signatureProvider,
                    requireValidSignature: true
                )
            } catch {
                guard trimmed == Self.defaultRulePackFeedURLString,
                      let fallbackURL = URL(string: Self.releaseRulePackURLString) else {
                    throw error
                }
                result = try await rulePackUpdater.fetchRulePack(
                    from: fallbackURL,
                    signatureProvider: signatureProvider,
                    requireValidSignature: true
                )
            }
            self.rulePack = result.pack
            self.rulePackSignatureStatus = result.signatureStatus
            self.ruleEvaluator = RuleEvaluator(rulePack: result.pack, fileSystem: fileSystem)
            self.rulePackStatusMessage = result.message
            notifyInsightsChanged()
            return result.message
        } catch {
            let msg = error.localizedDescription
            self.rulePackStatusMessage = msg
            return msg
        }
    }

    // MARK: - Privileged Helper (`ON-4`)

    func refreshPrivilegedHelperStatus() async {
        self.privilegedHelperStatus = await privilegedHelperClient.helperStatus()
    }

    func enablePrivilegedHelper() async -> String {
        do {
            try await privilegedHelperClient.registerHelper()
            await refreshPrivilegedHelperStatus()
            let msg = "Privileged helper status: \(privilegedHelperStatus.displayName)"
            privilegedHelperMessage = msg
            return msg
        } catch {
            await refreshPrivilegedHelperStatus()
            let msg = error.localizedDescription
            privilegedHelperMessage = msg
            return msg
        }
    }

    func disablePrivilegedHelper() async -> String {
        do {
            try await privilegedHelperClient.unregisterHelper()
            await refreshPrivilegedHelperStatus()
            let msg = "Privileged helper disabled."
            privilegedHelperMessage = msg
            return msg
        } catch {
            await refreshPrivilegedHelperStatus()
            let msg = error.localizedDescription
            privilegedHelperMessage = msg
            return msg
        }
    }

    func deleteLocalSnapshot(_ snapshot: LocalSnapshotInfo) async -> Result<Void, Error> {
        do {
            try await privilegedHelperClient.deleteLocalSnapshot(
                named: snapshot.name,
                onMountPath: snapshot.mountPath
            )
            await refreshVolumesAndPermissions()
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Appcast Updates (`6.9`)

    func resetAppcastURL() {
        appcastURLString = Self.defaultAppcastURLString
        updateCheckMessage = nil
    }

    func checkForUpdates() async {
        let trimmed = appcastURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let primaryURL = URL(string: trimmed),
              let scheme = primaryURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http" || scheme == "file" else {
            updateCheckMessage = "Enter a valid Appcast XML URL."
            return
        }

        isCheckingForUpdates = true
        defer { isCheckingForUpdates = false }

        let currentVersion = ReclaimAppMetadata.marketingVersion
        do {
            let info: AppUpdateInfo?
            do {
                info = try await AppUpdateChecker.checkForUpdates(
                    appcastURL: primaryURL,
                    channel: updateChannel,
                    currentVersion: currentVersion
                )
            } catch {
                guard trimmed == Self.defaultAppcastURLString,
                      let fallbackURL = URL(string: Self.releaseAppcastURLString) else {
                    throw error
                }
                info = try await AppUpdateChecker.checkForUpdates(
                    appcastURL: fallbackURL,
                    channel: updateChannel,
                    currentVersion: currentVersion
                )
            }
            self.latestUpdateInfo = info
            if let info {
                if info.isNewer {
                    self.updateCheckMessage = "Update available: v\(info.version) (\(info.channel.displayName))"
                } else {
                    self.updateCheckMessage = "You’re up to date (v\(currentVersion), latest on \(updateChannel.displayName) is v\(info.version))."
                }
            } else {
                self.updateCheckMessage = "No releases found for \(updateChannel.displayName) channel."
            }
        } catch {
            self.updateCheckMessage = error.localizedDescription
        }
    }
}
