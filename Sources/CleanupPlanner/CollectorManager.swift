import Foundation
import PlatformAbstraction
import RulesEngine
import ScannerCore

/// Cleanup actions supported by Reclaim's collector and execution pipeline.
public enum CleanupActionType: String, Codable, Sendable, CaseIterable, Hashable {
    case moveToTrash
    case deletePermanently
    case moveToFolder
    case compressArchive
    case ignoreForever

    public var displayName: String {
        switch self {
        case .moveToTrash: "Move to Trash"
        case .deletePermanently: "Delete Permanently"
        case .moveToFolder: "Move to Folder"
        case .compressArchive: "Compress to Archive"
        case .ignoreForever: "Ignore Forever"
        }
    }

    public var isDestructive: Bool {
        switch self {
        case .moveToTrash, .deletePermanently, .moveToFolder:
            true
        case .compressArchive, .ignoreForever:
            false
        }
    }
}

/// An item staged in the cleanup collector basket.
public struct CollectorItem: Sendable, Identifiable, Hashable, Codable {
    public let id: UUID
    public let nodeID: NodeID?
    public let path: String
    public let name: String
    public let allocatedSize: UInt64
    public let riskLevel: RiskLevel
    public let reason: String
    public let regenerationInfo: String
    public let ownerApp: String?
    public let isExplicitSelection: Bool

    public init(
        id: UUID = UUID(),
        nodeID: NodeID? = nil,
        path: String,
        name: String,
        allocatedSize: UInt64,
        riskLevel: RiskLevel,
        reason: String,
        regenerationInfo: String = "",
        ownerApp: String? = nil,
        isExplicitSelection: Bool = true
    ) {
        self.id = id
        self.nodeID = nodeID
        self.path = SafetyGuard.normalizePath(path)
        self.name = name
        self.allocatedSize = allocatedSize
        self.riskLevel = riskLevel
        self.reason = reason
        self.regenerationInfo = regenerationInfo
        self.ownerApp = ownerApp
        self.isExplicitSelection = isExplicitSelection
    }
}

/// Dry-run evaluation of a single `CollectorItem` under a proposed `CleanupActionType`.
public struct CleanupPlanItem: Sendable, Identifiable, Hashable {
    public var id: UUID { item.id }
    public let item: CollectorItem
    public let action: CleanupActionType
    public let verdict: SafetyVerdict
    public let willProceed: Bool

    public init(
        item: CollectorItem,
        action: CleanupActionType,
        verdict: SafetyVerdict,
        willProceed: Bool
    ) {
        self.item = item
        self.action = action
        self.verdict = verdict
        self.willProceed = willProceed
    }
}

/// Dry-run preview summarizing allowed, warning, and blocked items before execution.
public struct CleanupDryRunPlan: Sendable {
    public let items: [CleanupPlanItem]
    public let allowedBytes: UInt64
    public let blockedItems: [CleanupPlanItem]
    public let warningItems: [CleanupPlanItem]
    public let requiresTimeMachineWarning: Bool
    public let timeMachineStatus: TimeMachineStatus

    public init(
        items: [CleanupPlanItem],
        allowedBytes: UInt64,
        blockedItems: [CleanupPlanItem],
        warningItems: [CleanupPlanItem],
        requiresTimeMachineWarning: Bool,
        timeMachineStatus: TimeMachineStatus
    ) {
        self.items = items
        self.allowedBytes = allowedBytes
        self.blockedItems = blockedItems
        self.warningItems = warningItems
        self.requiresTimeMachineWarning = requiresTimeMachineWarning
        self.timeMachineStatus = timeMachineStatus
    }

    /// Total bytes across items that triggered warnings.
    public var warningBytes: UInt64 {
        warningItems.reduce(0) { $0 &+ $1.item.allocatedSize }
    }

    /// Total bytes across hard-blocked items.
    public var blockedBytes: UInt64 {
        blockedItems.reduce(0) { $0 &+ $1.item.allocatedSize }
    }
}

/// Outcome of executing a cleanup action on a single item.
public struct CleanupItemOutcome: Sendable, Codable, Identifiable, Hashable {
    public let id: UUID
    public let path: String
    public let allocatedSize: UInt64
    public let action: CleanupActionType
    public let succeeded: Bool
    public let errorMessage: String?
    public let trashReceipt: TrashReceipt?

    public init(
        id: UUID = UUID(),
        path: String,
        allocatedSize: UInt64,
        action: CleanupActionType,
        succeeded: Bool,
        errorMessage: String? = nil,
        trashReceipt: TrashReceipt? = nil
    ) {
        self.id = id
        self.path = path
        self.allocatedSize = allocatedSize
        self.action = action
        self.succeeded = succeeded
        self.errorMessage = errorMessage
        self.trashReceipt = trashReceipt
    }
}

/// Aggregate result of executing a `CleanupDryRunPlan`.
public struct CleanupExecutionResult: Sendable, Codable {
    public let id: UUID
    public let executedAt: Date
    public let freedBytes: UInt64
    public let succeededCount: Int
    public let failedCount: Int
    public let outcomes: [CleanupItemOutcome]
    public let canUndo: Bool

    public init(
        id: UUID = UUID(),
        executedAt: Date = Date(),
        freedBytes: UInt64,
        succeededCount: Int,
        failedCount: Int,
        outcomes: [CleanupItemOutcome],
        canUndo: Bool
    ) {
        self.id = id
        self.executedAt = executedAt
        self.freedBytes = freedBytes
        self.succeededCount = succeededCount
        self.failedCount = failedCount
        self.outcomes = outcomes
        self.canUndo = canUndo
    }
}

/// Result of restoring trashed items from a previous `CleanupExecutionResult`.
public struct UndoResult: Sendable, Codable, Hashable {
    public let restoredCount: Int
    public let failedCount: Int
    public let restoredBytes: UInt64
    public let errors: [String]

    public init(
        restoredCount: Int,
        failedCount: Int,
        restoredBytes: UInt64,
        errors: [String]
    ) {
        self.restoredCount = restoredCount
        self.failedCount = failedCount
        self.restoredBytes = restoredBytes
        self.errors = errors
    }
}

/// Persistent audit log entry recording every cleanup or undo action attempted by Reclaim.
public struct ActionLogEntry: Sendable, Codable, Identifiable, Hashable {
    public let id: UUID
    public let timestamp: Date
    public let path: String
    public let action: String
    public let sizeBytes: UInt64
    public let outcome: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        path: String,
        action: String,
        sizeBytes: UInt64,
        outcome: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.path = path
        self.action = action
        self.sizeBytes = sizeBytes
        self.outcome = outcome
    }
}

/// Actor managing the cleanup collector basket, dry-run planning, execution, undo, ignore list, and action audit log.
public actor CollectorManager {
    public private(set) var items: [CollectorItem] = []
    public private(set) var ignoredPaths: Set<String> = []
    public private(set) var actionLog: [ActionLogEntry] = []

    private let safetyGuard: SafetyGuard
    private let storageDirectory: URL?

    public init(
        safetyGuard: SafetyGuard = SafetyGuard(),
        storageDirectory: URL? = nil
    ) {
        self.safetyGuard = safetyGuard
        self.storageDirectory = storageDirectory
        if let storageDirectory {
            let loaded = Self.loadPersistedState(from: storageDirectory)
            self.ignoredPaths = loaded.ignoredPaths
            self.actionLog = loaded.actionLog
        }
    }

    /// Total allocated bytes currently staged in the collector basket.
    public var totalSelectedBytes: UInt64 {
        items.reduce(0) { $0 &+ $1.allocatedSize }
    }

    // MARK: - Basket & Ignore List Management

    /// Stages an item in the collector unless a normalized path duplicate is already present.
    public func add(_ item: CollectorItem) {
        let normalized = SafetyGuard.normalizePath(item.path)
        guard !items.contains(where: { $0.path == normalized }) else { return }
        items.append(item)
    }

    /// Stages multiple items in the collector, skipping duplicates.
    public func add(contentsOf newItems: [CollectorItem]) {
        for item in newItems {
            add(item)
        }
    }

    /// Removes the collector item with the given `id`.
    public func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    /// Removes the collector item matching `path`.
    public func remove(path: String) {
        let normalized = SafetyGuard.normalizePath(path)
        items.removeAll { $0.path == normalized }
    }

    /// Clears all staged items from the collector basket.
    public func removeAll() {
        items.removeAll()
    }

    /// Marks `path` as permanently ignored by smart cleanup recommendations.
    public func ignorePath(_ path: String) {
        let normalized = SafetyGuard.normalizePath(path)
        guard !normalized.isEmpty else { return }
        ignoredPaths.insert(normalized)
        persistState()
    }

    /// Removes `path` from the permanent ignore list.
    public func unignorePath(_ path: String) {
        let normalized = SafetyGuard.normalizePath(path)
        ignoredPaths.remove(normalized)
        persistState()
    }

    /// Returns `true` if `path` or any ancestor of `path` is in the permanent ignore list.
    public func isIgnored(_ path: String) -> Bool {
        let normalized = SafetyGuard.normalizePath(path)
        if ignoredPaths.contains(normalized) {
            return true
        }
        return ignoredPaths.contains { SafetyGuard.isSameOrSubpath(normalized, of: $0) }
    }

    // MARK: - Dry Run, Execution & Undo

    /// Evaluates every candidate item against `SafetyGuard`, destination constraints, and Time Machine status.
    public func dryRun(
        items: [CollectorItem],
        action: CleanupActionType,
        destinationDir: String?,
        fileSystem: any FileSystemProvider,
        volumeProvider: any VolumeInfoProvider
    ) async -> CleanupDryRunPlan {
        let normalizedDest = destinationDir.map(SafetyGuard.normalizePath).flatMap { $0.isEmpty ? nil : $0 }

        var planItems: [CleanupPlanItem] = []
        var blockedItems: [CleanupPlanItem] = []
        var warningItems: [CleanupPlanItem] = []
        var allowedBytes: UInt64 = 0

        for item in items {
            let verdict = evaluateItem(
                item,
                action: action,
                destinationDir: normalizedDest,
                fileSystem: fileSystem
            )

            let willProceed = verdict.isAllowed
            let planItem = CleanupPlanItem(
                item: item,
                action: action,
                verdict: verdict,
                willProceed: willProceed
            )
            planItems.append(planItem)

            switch verdict {
            case .allowed:
                allowedBytes &+= item.allocatedSize
            case .requiresWarning:
                warningItems.append(planItem)
            case .blocked:
                blockedItems.append(planItem)
            }
        }

        let tmStatus = await volumeProvider.timeMachineStatus()
        let hasActionableCandidates = planItems.contains { !$0.verdict.isBlocked }
        let requiresTMWarning = action == .deletePermanently
            && hasActionableCandidates
            && !tmStatus.hasRecentBackup

        return CleanupDryRunPlan(
            items: planItems,
            allowedBytes: allowedBytes,
            blockedItems: blockedItems,
            warningItems: warningItems,
            requiresTimeMachineWarning: requiresTMWarning,
            timeMachineStatus: tmStatus
        )
    }

    /// Executes a previously computed `CleanupDryRunPlan`.
    /// Hard-blocked items are never executed; warning items only proceed when `allowWarnings` is `true`.
    public func execute(
        plan: CleanupDryRunPlan,
        destinationDir: String?,
        allowWarnings: Bool,
        fileSystem: any FileSystemProvider,
        trashProvider: any TrashProvider
    ) async -> CleanupExecutionResult {
        let normalizedDest = destinationDir.map(SafetyGuard.normalizePath).flatMap { $0.isEmpty ? nil : $0 }
        var outcomes: [CleanupItemOutcome] = []
        var freedBytes: UInt64 = 0
        var succeededCount = 0
        var failedCount = 0
        var anyUndoable = false

        for planItem in plan.items {
            let item = planItem.item
            let action = planItem.action

            switch planItem.verdict {
            case .blocked(_, let reason):
                failedCount += 1
                let outcome = CleanupItemOutcome(
                    path: item.path,
                    allocatedSize: item.allocatedSize,
                    action: action,
                    succeeded: false,
                    errorMessage: "Blocked by safety guard: \(reason)",
                    trashReceipt: nil
                )
                outcomes.append(outcome)
                appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "blocked: \(reason)")
                continue

            case .requiresWarning(let reasons):
                if !allowWarnings {
                    failedCount += 1
                    let msg = "Skipped pending warning acknowledgement: \(reasons.joined(separator: " "))"
                    let outcome = CleanupItemOutcome(
                        path: item.path,
                        allocatedSize: item.allocatedSize,
                        action: action,
                        succeeded: false,
                        errorMessage: msg,
                        trashReceipt: nil
                    )
                    outcomes.append(outcome)
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "skipped_warning")
                    continue
                }

            case .allowed:
                break
            }

            // Defense-in-depth re-evaluation right before filesystem mutation.
            if action.isDestructive {
                let liveVerdict = safetyGuard.evaluate(
                    path: item.path,
                    isPermanentDelete: action == .deletePermanently,
                    isExplicitUserSelection: item.isExplicitSelection,
                    fileSystem: fileSystem
                )
                if case .blocked(_, let liveReason) = liveVerdict {
                    failedCount += 1
                    let outcome = CleanupItemOutcome(
                        path: item.path,
                        allocatedSize: item.allocatedSize,
                        action: action,
                        succeeded: false,
                        errorMessage: "Blocked at execution time: \(liveReason)",
                        trashReceipt: nil
                    )
                    outcomes.append(outcome)
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "blocked_live: \(liveReason)")
                    continue
                }
            }

            do {
                switch action {
                case .moveToTrash:
                    let receipt = try trashProvider.moveToTrash(at: item.path, allocatedSize: item.allocatedSize)
                    succeededCount += 1
                    freedBytes &+= item.allocatedSize
                    anyUndoable = true
                    items.removeAll { $0.id == item.id || $0.path == item.path }
                    outcomes.append(
                        CleanupItemOutcome(
                            path: item.path,
                            allocatedSize: item.allocatedSize,
                            action: action,
                            succeeded: true,
                            trashReceipt: receipt
                        )
                    )
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "success")

                case .deletePermanently:
                    try trashProvider.deletePermanently(at: item.path)
                    succeededCount += 1
                    freedBytes &+= item.allocatedSize
                    items.removeAll { $0.id == item.id || $0.path == item.path }
                    outcomes.append(
                        CleanupItemOutcome(
                            path: item.path,
                            allocatedSize: item.allocatedSize,
                            action: action,
                            succeeded: true
                        )
                    )
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "success")

                case .moveToFolder:
                    guard let destDir = normalizedDest else {
                        throw PlatformError.operationFailed(message: "Destination directory is required for moveToFolder.")
                    }
                    let targetPath = uniqueDestinationPath(
                        in: destDir,
                        filename: item.name.isEmpty ? lastPathComponent(of: item.path) : item.name,
                        extensionOverride: nil,
                        fileSystem: fileSystem
                    )
                    try fileSystem.moveItem(from: item.path, to: targetPath)
                    succeededCount += 1
                    freedBytes &+= item.allocatedSize
                    items.removeAll { $0.id == item.id || $0.path == item.path }
                    outcomes.append(
                        CleanupItemOutcome(
                            path: item.path,
                            allocatedSize: item.allocatedSize,
                            action: action,
                            succeeded: true
                        )
                    )
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "moved_to: \(targetPath)")

                case .compressArchive:
                    guard let destDir = normalizedDest else {
                        throw PlatformError.operationFailed(message: "Destination directory is required for compressArchive.")
                    }
                    let baseName = item.name.isEmpty ? lastPathComponent(of: item.path) : item.name
                    let archivePath = uniqueDestinationPath(
                        in: destDir,
                        filename: baseName,
                        extensionOverride: "zip",
                        fileSystem: fileSystem
                    )
                    try fileSystem.compressItem(at: item.path, to: archivePath)
                    succeededCount += 1
                    items.removeAll { $0.id == item.id || $0.path == item.path }
                    outcomes.append(
                        CleanupItemOutcome(
                            path: item.path,
                            allocatedSize: item.allocatedSize,
                            action: action,
                            succeeded: true
                        )
                    )
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "archived_to: \(archivePath)")

                case .ignoreForever:
                    ignoredPaths.insert(item.path)
                    succeededCount += 1
                    items.removeAll { $0.id == item.id || $0.path == item.path }
                    outcomes.append(
                        CleanupItemOutcome(
                            path: item.path,
                            allocatedSize: item.allocatedSize,
                            action: action,
                            succeeded: true
                        )
                    )
                    appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "ignored")
                }
            } catch {
                failedCount += 1
                let message = error.localizedDescription
                outcomes.append(
                    CleanupItemOutcome(
                        path: item.path,
                        allocatedSize: item.allocatedSize,
                        action: action,
                        succeeded: false,
                        errorMessage: message
                    )
                )
                appendLog(path: item.path, action: action.rawValue, sizeBytes: item.allocatedSize, outcome: "failed: \(message)")
            }
        }

        persistState()

        return CleanupExecutionResult(
            executedAt: Date(),
            freedBytes: freedBytes,
            succeededCount: succeededCount,
            failedCount: failedCount,
            outcomes: outcomes,
            canUndo: anyUndoable
        )
    }

    /// Restores items moved to Trash in a previous `CleanupExecutionResult`.
    public func undo(
        result: CleanupExecutionResult,
        trashProvider: any TrashProvider
    ) async -> UndoResult {
        var restoredCount = 0
        var failedCount = 0
        var restoredBytes: UInt64 = 0
        var errors: [String] = []

        for outcome in result.outcomes {
            guard outcome.succeeded, let receipt = outcome.trashReceipt else { continue }
            do {
                try trashProvider.restore(receipt: receipt)
                restoredCount += 1
                restoredBytes &+= receipt.allocatedSize
                appendLog(
                    path: receipt.originalPath,
                    action: "undoMoveToTrash",
                    sizeBytes: receipt.allocatedSize,
                    outcome: "restored"
                )
            } catch {
                failedCount += 1
                let msg = "Failed to restore \(receipt.originalPath): \(error.localizedDescription)"
                errors.append(msg)
                appendLog(
                    path: receipt.originalPath,
                    action: "undoMoveToTrash",
                    sizeBytes: receipt.allocatedSize,
                    outcome: "failed: \(error.localizedDescription)"
                )
            }
        }

        persistState()

        return UndoResult(
            restoredCount: restoredCount,
            failedCount: failedCount,
            restoredBytes: restoredBytes,
            errors: errors
        )
    }

    // MARK: - Action Log Export

    /// Exports the full cleanup action audit log as pretty-printed ISO-8601 JSON.
    public func exportActionLogJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(actionLog)
    }

    /// Exports the full cleanup action audit log as RFC 4180 CSV.
    public func exportActionLogCSV() -> String {
        var lines: [String] = ["id,timestamp,path,action,size_bytes,outcome"]
        lines.reserveCapacity(actionLog.count + 1)

        for entry in actionLog {
            let row = [
                csvEscape(entry.id.uuidString),
                csvEscape(entry.timestamp.formatted(.iso8601)),
                csvEscape(entry.path),
                csvEscape(entry.action),
                String(entry.sizeBytes),
                csvEscape(entry.outcome)
            ].joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Private Helpers

    private func evaluateItem(
        _ item: CollectorItem,
        action: CleanupActionType,
        destinationDir: String?,
        fileSystem: any FileSystemProvider
    ) -> SafetyVerdict {
        if action == .ignoreForever {
            return .allowed
        }

        if action == .moveToFolder || action == .compressArchive {
            guard let destinationDir else {
                return .requiresWarning(reasons: ["Destination folder must be specified for \(action.displayName)."])
            }
            if SafetyGuard.isSameOrSubpath(destinationDir, of: item.path) {
                return .blocked(
                    category: .coreLibrary,
                    reason: "Destination folder (\(destinationDir)) cannot be inside the source path (\(item.path))."
                )
            }
            let destVerdict = safetyGuard.evaluate(
                path: destinationDir,
                isPermanentDelete: false,
                isExplicitUserSelection: true,
                fileSystem: fileSystem
            )
            if case .blocked(let cat, let reason) = destVerdict {
                return .blocked(category: cat, reason: "Protected destination path: \(reason)")
            }
        }

        let verdict = safetyGuard.evaluate(
            path: item.path,
            isPermanentDelete: action == .deletePermanently,
            isExplicitUserSelection: item.isExplicitSelection,
            fileSystem: fileSystem
        )

        if action == .compressArchive, case .requiresWarning = verdict {
            // Archiving is non-destructive; suppress deletion warnings such as recent modification or uninstall flow.
            return .allowed
        }

        return verdict
    }

    private func appendLog(path: String, action: String, sizeBytes: UInt64, outcome: String) {
        actionLog.append(
            ActionLogEntry(
                timestamp: Date(),
                path: path,
                action: action,
                sizeBytes: sizeBytes,
                outcome: outcome
            )
        )
    }

    private func uniqueDestinationPath(
        in directory: String,
        filename: String,
        extensionOverride: String?,
        fileSystem: any FileSystemProvider
    ) -> String {
        let cleanDir = SafetyGuard.normalizePath(directory)
        let base: String
        let ext: String
        if let extensionOverride {
            base = filename
            ext = extensionOverride
        } else if let dotIdx = filename.lastIndex(of: "."), dotIdx != filename.startIndex {
            base = String(filename[..<dotIdx])
            ext = String(filename[filename.index(after: dotIdx)...])
        } else {
            base = filename
            ext = ""
        }

        let initialName = ext.isEmpty ? base : "\(base).\(ext)"
        let initialPath = cleanDir == "/" ? "/\(initialName)" : "\(cleanDir)/\(initialName)"
        if !fileSystem.exists(at: initialPath) {
            return initialPath
        }

        var counter = 2
        while counter < 10_000 {
            let candidateName = ext.isEmpty ? "\(base) (\(counter))" : "\(base) (\(counter)).\(ext)"
            let candidatePath = cleanDir == "/" ? "/\(candidateName)" : "\(cleanDir)/\(candidateName)"
            if !fileSystem.exists(at: candidatePath) {
                return candidatePath
            }
            counter += 1
        }

        let fallbackName = ext.isEmpty ? "\(base)-\(UUID().uuidString)" : "\(base)-\(UUID().uuidString).\(ext)"
        return cleanDir == "/" ? "/\(fallbackName)" : "\(cleanDir)/\(fallbackName)"
    }

    private func lastPathComponent(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    private func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }

    // MARK: - Optional Persistence

    private struct PersistedCollectorState: Codable {
        var ignoredPaths: [String]
        var actionLog: [ActionLogEntry]
    }

    private func persistState() {
        guard let storageDirectory else { return }
        do {
            try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
            let state = PersistedCollectorState(
                ignoredPaths: ignoredPaths.sorted(),
                actionLog: actionLog
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            let fileURL = storageDirectory.appendingPathComponent("collector-state.json")
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Persistence failure should not abort cleanup operations.
        }
    }

    private static func loadPersistedState(from storageDirectory: URL) -> (ignoredPaths: Set<String>, actionLog: [ActionLogEntry]) {
        let fileURL = storageDirectory.appendingPathComponent("collector-state.json")
        guard let data = try? Data(contentsOf: fileURL) else {
            return ([], [])
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let state = try? decoder.decode(PersistedCollectorState.self, from: data) else {
            return ([], [])
        }
        return (Set(state.ignoredPaths), state.actionLog)
    }
}
