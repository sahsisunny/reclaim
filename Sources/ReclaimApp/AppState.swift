import AppKit
import CleanupPlanner
import Foundation
import Observation
import PlatformAbstraction
import ReclaimPlatformMacOS
import RulesEngine
import ScannerCore
import Snapshots
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Settings & Navigation Models

enum AppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum SizeUnitStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case decimal
    case binary

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .decimal: "Decimal (GB, 1000-based)"
        case .binary: "Binary (GiB, 1024-based)"
        }
    }
}

enum ColorPaletteMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case standard
    case colorBlindSafe
    case highContrast

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: "Standard"
        case .colorBlindSafe: "Color-Blind Safe"
        case .highContrast: "High Contrast"
        }
    }
}

enum LiveMapRefreshMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case fast05s
    case balanced15s
    case lowMemory3s
    case endOnly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fast05s: "Every 0.5 s (More memory)"
        case .balanced15s: "Every 1.5 s (Balanced)"
        case .lowMemory3s: "Every 3.0 s (Lower memory)"
        case .endOnly: "At Scan End Only (Lowest memory)"
        }
    }

    var emitPartialTrees: Bool {
        self != .endOnly
    }

    var intervalSeconds: TimeInterval {
        switch self {
        case .fast05s: 0.5
        case .balanced15s: 1.5
        case .lowMemory3s: 3.0
        case .endOnly: 5.0
        }
    }
}

enum ScanResourceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case lowImpact
    case balanced
    case fast
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lowImpact: "Low Impact (2 threads, minimal CPU & memory)"
        case .balanced: "Balanced (Default — up to 4 threads, smooth multitasking)"
        case .fast: "Fast (Uses more CPU cores during scan)"
        case .custom: "Custom (Configure based on your system)"
        }
    }

    var maxConcurrency: Int {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        switch self {
        case .lowImpact: return 2
        case .balanced: return max(2, min(4, cores / 2))
        case .fast: return max(4, cores - 2)
        case .custom: return max(2, min(4, cores / 2))
        }
    }

    var qos: ScanQoS {
        switch self {
        case .lowImpact: .background
        case .balanced: .utility
        case .fast: .userInitiated
        case .custom: .utility
        }
    }

    var partialTreeInterval: TimeInterval {
        switch self {
        case .lowImpact: 2.5
        case .balanced: 1.5
        case .fast: 0.75
        case .custom: 1.5
        }
    }
}

enum ViewMode: String, CaseIterable, Identifiable, Sendable {
    case sunburst
    case treemap
    case list

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sunburst: "Sunburst"
        case .treemap: "Treemap"
        case .list: "List"
        }
    }

    var systemImage: String {
        switch self {
        case .sunburst: "circle.dashed"
        case .treemap: "square.grid.2x2"
        case .list: "list.bullet.indent"
        }
    }
}

enum TreemapColorMode: String, CaseIterable, Identifiable, Sendable {
    case kind
    case age
    case folder

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .kind: "By Type"
        case .age: "By Age"
        case .folder: "By Folder"
        }
    }
}

enum SidebarSelection: Hashable, Sendable {
    case home
    case volume(String)
    case smartCategory(SmartCategoryKind)
    case smartReview
    case systemData
    case reviewAndClean
    case appUninstall(String)
    case settings
    case exclusions
    case safety
    case permissions
    case unreadableAreas
    case about

    var isInPageUtility: Bool {
        switch self {
        case .home, .volume, .smartCategory, .smartReview, .systemData:
            return false
        default:
            return true
        }
    }
}

struct BreadcrumbItem: Identifiable, Hashable, Sendable {
    let id: NodeID
    let name: String
    let path: String
}

// MARK: - Byte Formatting

enum ByteFormatting {
    static func format(_ bytes: UInt64, unitStyle: SizeUnitStyle) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = unitStyle == .binary ? .binary : .decimal
        formatter.allowedUnits = [.useAll]
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: Int64(clamping: bytes))
    }
}

// MARK: - Per-Window AppState

@MainActor
@Observable
final class AppState {
    let windowID = UUID()
    let shared: SharedReclaimServices

    // Forwarding convenience accessors to SharedReclaimServices so all views work seamlessly
    var fileSystem: MacOSFileSystemProvider { shared.fileSystem }
    var trashProvider: MacOSTrashProvider { shared.trashProvider }
    var volumeProvider: MacOSVolumeInfoProvider { shared.volumeProvider }
    var permissionsProvider: MacOSPermissionsProvider { shared.permissionsProvider }
    var scanner: DiskScanner { shared.scanner }
    var collectorManager: CollectorManager { shared.collectorManager }
    var monitoringManager: MonitoringManager { shared.monitoringManager }
    var rulePack: RulePack { shared.rulePack }
    var rulePackSignatureStatus: RulePackSignatureStatus { shared.rulePackSignatureStatus }
    var ruleEvaluator: RuleEvaluator { shared.ruleEvaluator }

    var hasCompletedOnboarding: Bool {
        get { shared.hasCompletedOnboarding }
        set { shared.hasCompletedOnboarding = newValue }
    }
    var appearanceMode: AppearanceMode {
        get { shared.appearanceMode }
        set { shared.appearanceMode = newValue }
    }
    var sizeUnitStyle: SizeUnitStyle {
        get { shared.sizeUnitStyle }
        set { shared.sizeUnitStyle = newValue }
    }
    var colorPalette: ColorPaletteMode {
        get { shared.colorPalette }
        set { shared.colorPalette = newValue }
    }
    var scanResourceMode: ScanResourceMode {
        get { shared.scanResourceMode }
        set { shared.scanResourceMode = newValue }
    }
    var customMaxConcurrency: Int {
        get { shared.customMaxConcurrency }
        set { shared.customMaxConcurrency = newValue }
    }
    var customScanQoS: ScanQoS {
        get { shared.customScanQoS }
        set { shared.customScanQoS = newValue }
    }
    var customLiveMapMode: LiveMapRefreshMode {
        get { shared.customLiveMapMode }
        set { shared.customLiveMapMode = newValue }
    }
    var autoScanOnLaunch: Bool {
        get { shared.autoScanOnLaunch }
        set { shared.autoScanOnLaunch = newValue }
    }
    var largeFileThresholdMB: Int {
        get { shared.largeFileThresholdMB }
        set { shared.largeFileThresholdMB = newValue }
    }
    var oldFileThresholdDays: Int {
        get { shared.oldFileThresholdDays }
        set { shared.oldFileThresholdDays = newValue }
    }
    var exclusions: [String] {
        get { shared.exclusions }
        set { shared.exclusions = newValue }
    }

    var volumes: [VolumeInfo] { shared.volumes }
    var fdaStatus: FDAStatus { shared.fdaStatus }
    var localSnapshots: [LocalSnapshotInfo] { shared.localSnapshots }

    var collectorItems: [CollectorItem] { shared.collectorItems }
    var collectorTotalBytes: UInt64 { shared.collectorTotalBytes }
    var ignoredPaths: Set<String> { shared.ignoredPaths }
    var isPerformingCleanup: Bool { shared.isPerformingCleanup }
    var cleanupProgressLabel: String? { shared.cleanupProgressLabel }
    var lastCleanupResult: CleanupExecutionResult? {
        get { shared.lastCleanupResult }
        set { shared.lastCleanupResult = newValue }
    }
    var lastUndoResult: UndoResult? {
        get { shared.lastUndoResult }
        set { shared.lastUndoResult = newValue }
    }
    var actionLog: [ActionLogEntry] { shared.actionLog }

    // Per-Window Volume & Scan State
    var selectedVolumePath: String = "/"
    var isScanning: Bool = false
    var isPaused: Bool = false
    var scanProgress: ScanProgress?
    var latestPartialTree: ScanTree?
    var scanTree: ScanTree?
    var scanError: String?
    var currentNodeID: NodeID = invalidNodeID
    var selectedNodeID: NodeID = invalidNodeID
    var hoveredNodeID: NodeID = invalidNodeID
    var navigationHistory: [NodeID] = []
    var historyIndex: Int = -1
    var searchText: String = "" {
        didSet {
            filter.searchText = searchText
        }
    }
    var sortColumn: SortColumn = .allocatedSize
    var sortAscending: Bool = false
    var filter: ScanFilter = ScanFilter()
    var viewMode: ViewMode = .sunburst
    var treemapColorMode: TreemapColorMode = .kind
    var searchFocusTrigger: Int = 0

    // Live FSEvents Watch & Incremental Rescan (`SC-8`)
    var pendingChangedPaths: Set<String> = []
    var pendingChangedPathsCount: Int { pendingChangedPaths.count }
    var isIncrementalRescanning: Bool = false

    // Per-Window Insights State
    var smartCategories: [SmartCategorySummary] = []
    var ruleEvaluation: RuleEvaluationResult?
    var systemDataBreakdown: SystemDataBreakdown?
    var duplicateGroups: [DuplicateGroup] = []
    var similarPhotoGroups: [SimilarPhotoGroup] = []
    var isFindingDuplicates: Bool = false
    var isFindingSimilarPhotos: Bool = false

    // Per-Window In-Page Navigation
    var sidebarSelection: SidebarSelection = .home {
        didSet {
            if !sidebarSelection.isInPageUtility {
                previousNonUtilitySelection = sidebarSelection
            }
        }
    }
    var previousNonUtilitySelection: SidebarSelection = .home
    var showInspector: Bool = true
    var statusToastMessage: String?

    // Private Task Handles
    private var scanTask: Task<Void, Never>?
    private var scanControl: ScanControl?
    private var duplicatesTask: Task<Void, Never>?
    private var similarPhotosTask: Task<Void, Never>?
    private var insightsTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var fsWatcherTask: Task<Void, Never>?

    init(
        shared: SharedReclaimServices = SharedReclaimServices(),
        launchContext: WindowLaunchContext? = nil,
        isAuxiliaryRoot: Bool = false
    ) {
        self.shared = shared
        if let pending = shared.pendingNavigationSelection {
            shared.pendingNavigationSelection = nil
            self.sidebarSelection = pending
        } else if !isAuxiliaryRoot && !shared.hasCompletedOnboarding {
            self.sidebarSelection = .permissions
        }

        let id = self.windowID
        shared.windowInsightsCallbacks[id] = { [weak self] in
            self?.recomputeInsights()
        }
        shared.windowMutationCallbacks[id] = { [weak self] paths in
            self?.applyWorkspaceMutation(changedPaths: paths)
        }
        shared.windowNavigationCallbacks[id] = { [weak self] selection in
            self?.openInPage(selection)
        }

        if let startup = shared.startupVolume {
            self.selectedVolumePath = startup.mountPath
            self.sidebarSelection = .volume(startup.mountPath)
        }

        if let context = launchContext,
            let initialPath = context.initialPath,
            !initialPath.isEmpty,
            shared.consumeAutoScanFlag(for: context.id)
        {
            let normalized = ScanTree.normalizePath(initialPath)
            Task { @MainActor [weak self] in
                await self?.shared.bootstrapIfNeeded()
                self?.startScan(path: normalized)
            }
        } else if !isAuxiliaryRoot, shared.autoScanOnLaunch {
            Task { @MainActor [weak self] in
                await self?.shared.bootstrapIfNeeded()
                guard let self else { return }
                let target = self.startupVolume?.mountPath ?? "/"
                self.startScan(path: target)
            }
        }
    }

    // MARK: - Localization Helpers

    func l(_ key: String) -> String {
        L10n.string(key)
    }

    func localizedRiskName(_ risk: RiskLevel) -> String {
        L10n.riskName(risk)
    }

    // MARK: - Formatting & Computed Helpers

    func formatBytes(_ bytes: UInt64) -> String {
        ByteFormatting.format(bytes, unitStyle: sizeUnitStyle)
    }

    var startupVolume: VolumeInfo? {
        shared.startupVolume
    }

    var selectedVolumeInfo: VolumeInfo? {
        if case .volume(let mountPath) = sidebarSelection {
            return volumes.first(where: { $0.mountPath == mountPath }) ?? startupVolume
        }
        if let tree = scanTree,
            let matched =
                volumes
                .filter({
                    tree.rootPath == $0.mountPath
                        || tree.rootPath.hasPrefix($0.mountPath == "/" ? "/" : $0.mountPath + "/")
                })
                .max(by: { $0.mountPath.count < $1.mountPath.count })
        {
            return matched
        }
        return startupVolume
    }

    var menuBarLabel: String {
        guard let startup = startupVolume else { return "Reclaim" }
        let safeBytes = shared.menuBarSafeSavingsBytes
        if safeBytes > 0 {
            return "\(formatBytes(startup.availableBytes)) free • \(formatBytes(safeBytes)) safe"
        }
        return "\(formatBytes(startup.availableBytes)) free"
    }

    /// Returns the active tree (final completed tree, or live partial tree during a scan).
    var activeTree: ScanTree? {
        scanTree ?? latestPartialTree
    }

    var canNavigateBack: Bool {
        historyIndex > 0 && historyIndex < navigationHistory.count
    }

    var canNavigateForward: Bool {
        historyIndex >= 0 && historyIndex + 1 < navigationHistory.count
    }

    var canNavigateUp: Bool {
        guard let tree = scanTree, let node = tree.node(id: currentNodeID) else { return false }
        return currentNodeID != tree.rootID && node.parent != invalidNodeID
    }

    var parentAllocatedSize: UInt64 {
        guard let tree = activeTree else { return 0 }
        return tree.node(id: currentNodeID)?.allocatedSize ?? tree.totalAllocatedSize
    }

    var selectedPath: String? {
        guard let tree = activeTree, selectedNodeID != invalidNodeID else { return nil }
        let path = tree.path(of: selectedNodeID)
        return path.isEmpty ? nil : path
    }

    var isBusy: Bool {
        activeProgressLabel != nil
    }

    var activeProgressLabel: String? {
        if isScanning {
            if isPaused {
                if let p = scanProgress {
                    return "Paused • \(p.scannedFiles.formatted()) files"
                }
                return "Scan Paused"
            }
            if let p = scanProgress {
                return "Scanning • \(p.scannedFiles.formatted()) files · \(formatBytes(p.totalAllocatedBytes))"
            }
            return "Scanning disk…"
        }
        if isIncrementalRescanning {
            return "Refreshing disk changes…"
        }
        if shared.isPerformingCleanup {
            return shared.cleanupProgressLabel ?? "Processing cleanup…"
        }
        if isFindingDuplicates {
            return "Scanning exact duplicates…"
        }
        if isFindingSimilarPhotos {
            return "Analyzing similar photos…"
        }
        if shared.isUpdatingRulePack {
            return "Fetching signed rule pack…"
        }
        if shared.isCheckingForUpdates {
            return "Checking for updates…"
        }
        return nil
    }

    var isSearchOrDeepFilterActive: Bool {
        let trimmed = filter.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty || filter.minSize != nil || filter.kinds != nil
            || filter.olderThanDays != nil || filter.notOpenedForDays != nil
    }

    var displayedChildren: [NodeID] {
        guard let tree = activeTree, currentNodeID != invalidNodeID else { return [] }
        let trimmed = filter.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return ScanQueryEngine.search(
                in: tree, under: currentNodeID, filter: filter, limit: 500)
        }
        return ScanQueryEngine.sortedChildren(
            of: currentNodeID,
            in: tree,
            sortBy: sortColumn,
            ascending: sortAscending,
            filter: filter
        )
    }

    var breadcrumbs: [BreadcrumbItem] {
        guard let tree = activeTree, currentNodeID != invalidNodeID else { return [] }
        var chain: [BreadcrumbItem] = []
        var cursor = currentNodeID
        while cursor != invalidNodeID {
            guard let node = tree.node(id: cursor) else { break }
            let path = tree.path(of: cursor)
            let name: String
            if cursor == tree.rootID {
                name =
                    path == "/"
                    ? "Macintosh HD"
                    : (URL(fileURLWithPath: path).lastPathComponent.isEmpty
                        ? path : URL(fileURLWithPath: path).lastPathComponent)
            } else {
                name = tree.name(of: cursor)
            }
            chain.append(BreadcrumbItem(id: cursor, name: name, path: path))
            if cursor == tree.rootID { break }
            cursor = node.parent
        }
        return chain.reversed()
    }

    // MARK: - Volumes & Permissions

    func refreshVolumesAndPermissions() async {
        await shared.refreshVolumesAndPermissions()
        if !volumes.contains(where: { $0.mountPath == selectedVolumePath }),
            let startup = startupVolume
        {
            selectedVolumePath = startup.mountPath
            if case .volume = sidebarSelection {
                sidebarSelection = .volume(startup.mountPath)
            }
        }
    }

    // MARK: - Scanning & FSEvents Live Watch (`SC-8`)

    func startScan(path: String) {
        let normalized = ScanTree.normalizePath(path)
        scanTask?.cancel()
        scanControl?.cancel()
        duplicatesTask?.cancel()
        similarPhotosTask?.cancel()
        stopWatchingChanges()
        pendingChangedPaths.removeAll()

        let control = ScanControl()
        scanControl = control
        isScanning = true
        isPaused = false
        scanError = nil
        scanProgress = nil
        latestPartialTree = nil
        scanTree = nil
        currentNodeID = invalidNodeID
        selectedNodeID = invalidNodeID
        hoveredNodeID = invalidNodeID
        navigationHistory = []
        historyIndex = -1
        duplicateGroups = []
        similarPhotoGroups = []
        isFindingDuplicates = false
        isFindingSimilarPhotos = false

        let matchingVolume =
            volumes
            .filter {
                normalized == $0.mountPath
                    || normalized.hasPrefix($0.mountPath == "/" ? "/" : $0.mountPath + "/")
            }
            .max(by: { $0.mountPath.count < $1.mountPath.count })
        if let matchingVolume {
            selectedVolumePath = matchingVolume.mountPath
            sidebarSelection = .volume(matchingVolume.mountPath)
        }

        let config = ScanConfiguration(
            rootPath: normalized,
            skipOtherMounts: true,
            exclusions: exclusions,
            expandPackages: true,
            maxConcurrency: shared.effectiveMaxConcurrency,
            qos: shared.effectiveScanQoS,
            emitPartialTrees: shared.effectiveEmitPartialTrees,
            partialTreeInterval: shared.effectivePartialTreeInterval
        )
        let diskScanner = self.scanner

        scanTask = Task(priority: shared.effectiveScanQoS.taskPriority) { [weak self] in
            guard let self else { return }
            let stream = diskScanner.scanStream(configuration: config, control: control)
            for await event in stream {
                if Task.isCancelled { break }
                switch event {
                case .progress(let progress):
                    self.scanProgress = progress
                    self.isPaused = progress.isPaused
                    if let partial = progress.partialTree {
                        self.latestPartialTree = partial
                        if self.currentNodeID == invalidNodeID {
                            self.currentNodeID = partial.rootID
                            self.selectedNodeID = partial.rootID
                        }
                    }
                case .completed(let tree):
                    self.finishScan(with: tree)
                case .cancelled(let partial):
                    self.isScanning = false
                    self.isPaused = false
                    self.latestPartialTree = nil
                    self.scanProgress = nil
                    if let partial {
                        self.finishScan(with: partial)
                        self.showToast("Scan cancelled (showing partial results)")
                    } else {
                        self.showToast("Scan cancelled")
                    }
                case .failed(let message):
                    self.isScanning = false
                    self.isPaused = false
                    self.latestPartialTree = nil
                    self.scanProgress = nil
                    self.scanError = message
                }
            }
        }
    }

    func rescanCurrentRoot() {
        let root = scanTree?.rootPath ?? selectedVolumePath
        startScan(path: root)
    }

    func incrementalRescan() {
        guard let previousTree = scanTree,
            !pendingChangedPaths.isEmpty,
            !isScanning,
            !isIncrementalRescanning
        else {
            return
        }

        let changed = pendingChangedPaths
        let currentPath =
            currentNodeID != invalidNodeID
            ? previousTree.path(of: currentNodeID) : previousTree.rootPath
        let selectedPathBefore =
            selectedNodeID != invalidNodeID
            ? previousTree.path(of: selectedNodeID) : previousTree.rootPath
        let config = ScanConfiguration(
            rootPath: previousTree.rootPath,
            skipOtherMounts: true,
            exclusions: exclusions,
            expandPackages: true,
            maxConcurrency: shared.effectiveMaxConcurrency,
            qos: shared.effectiveScanQoS,
            emitPartialTrees: shared.effectiveEmitPartialTrees,
            partialTreeInterval: shared.effectivePartialTreeInterval
        )
        let diskScanner = self.scanner
        isIncrementalRescanning = true

        Task { [weak self] in
            guard let self else { return }
            defer { self.isIncrementalRescanning = false }
            do {
                let updatedTree = try await diskScanner.incrementalRescan(
                    previousTree: previousTree,
                    changedPaths: changed,
                    configuration: config
                )
                self.pendingChangedPaths.subtract(changed)
                self.scanTree = updatedTree

                let resolvedCurrent =
                    updatedTree.findNode(byPath: currentPath) ?? updatedTree.rootID
                let resolvedSelected =
                    updatedTree.findNode(byPath: selectedPathBefore) ?? resolvedCurrent
                self.currentNodeID = resolvedCurrent
                self.selectedNodeID = resolvedSelected
                self.navigationHistory = [resolvedCurrent]
                self.historyIndex = 0
                self.recomputeInsights()
                self.startWatchingChanges(at: updatedTree.rootPath)
                self.showToast(
                    "Refreshed \(changed.count) filesystem change\(changed.count == 1 ? "" : "s")")
            } catch {
                self.showToast("Incremental rescan failed: \(error.localizedDescription)")
            }
        }
    }

    func applyWorkspaceMutation(changedPaths: Set<String>) {
        // Filter stale duplicate/similar groups immediately on every open screen.
        let fs = self.fileSystem
        if !duplicateGroups.isEmpty {
            duplicateGroups = duplicateGroups.compactMap { group in
                let remaining = group.paths.filter { fs.exists(at: $0) }
                guard remaining.count >= 2 else { return nil }
                let remainingIndices = group.paths.enumerated().compactMap { idx, path in
                    fs.exists(at: path) ? idx : nil
                }
                let nodeIDs = remainingIndices.compactMap { idx in
                    idx < group.nodeIDs.count ? group.nodeIDs[idx] : nil
                }
                return DuplicateGroup(
                    id: group.id,
                    sha256: group.sha256,
                    fileSize: group.fileSize,
                    nodeIDs: nodeIDs,
                    paths: remaining
                )
            }
        }

        if !similarPhotoGroups.isEmpty {
            let treeSnapshot = scanTree
            similarPhotoGroups = similarPhotoGroups.compactMap { group in
                let survivingIndices = group.paths.enumerated().compactMap { idx, path in
                    fs.exists(at: path) ? idx : nil
                }
                guard survivingIndices.count >= 2 else { return nil }
                let paths = survivingIndices.map { group.paths[$0] }
                let nodeIDs = survivingIndices.compactMap { idx in
                    idx < group.nodeIDs.count ? group.nodeIDs[idx] : nil
                }
                let sizes: [UInt64] = nodeIDs.compactMap { id in
                    treeSnapshot?.node(id: id)?.allocatedSize
                }
                let total = sizes.isEmpty ? group.totalBytes : sizes.reduce(0, &+)
                let maxSize = sizes.max() ?? 0
                let savings = total > maxSize ? (total - maxSize) : group.potentialSavingsBytes
                return SimilarPhotoGroup(
                    id: group.id,
                    nodeIDs: nodeIDs,
                    paths: paths,
                    totalBytes: total,
                    potentialSavingsBytes: savings,
                    maxHammingDistance: group.maxHammingDistance
                )
            }
        }

        guard let previousTree = scanTree, !isScanning else {
            recomputeInsights()
            return
        }

        let rootNorm = ScanTree.normalizePath(previousTree.rootPath)
        var overlapping: Set<String> = []
        for raw in changedPaths {
            let norm = ScanTree.normalizePath(raw)
            let parent = (norm as NSString).deletingLastPathComponent
            for candidate in [norm, parent] where !candidate.isEmpty {
                if rootNorm == "/" || candidate == rootNorm || candidate.hasPrefix(rootNorm + "/") {
                    overlapping.insert(candidate)
                }
            }
        }

        guard !overlapping.isEmpty, !isIncrementalRescanning else {
            recomputeInsights()
            return
        }

        let currentPath =
            currentNodeID != invalidNodeID
            ? previousTree.path(of: currentNodeID) : previousTree.rootPath
        let selectedPathBefore =
            selectedNodeID != invalidNodeID
            ? previousTree.path(of: selectedNodeID) : previousTree.rootPath
        let config = ScanConfiguration(
            rootPath: previousTree.rootPath,
            skipOtherMounts: true,
            exclusions: exclusions,
            expandPackages: true,
            maxConcurrency: shared.effectiveMaxConcurrency,
            qos: shared.effectiveScanQoS,
            emitPartialTrees: shared.effectiveEmitPartialTrees,
            partialTreeInterval: shared.effectivePartialTreeInterval
        )
        let diskScanner = self.scanner
        isIncrementalRescanning = true

        Task { [weak self] in
            guard let self else { return }
            defer { self.isIncrementalRescanning = false }
            do {
                let updatedTree = try await diskScanner.incrementalRescan(
                    previousTree: previousTree,
                    changedPaths: overlapping,
                    configuration: config
                )
                self.pendingChangedPaths.subtract(changedPaths)
                self.scanTree = updatedTree

                let resolvedCurrent = Self.nearestSurvivingNodeID(for: currentPath, in: updatedTree)
                let resolvedSelected = Self.nearestSurvivingNodeID(for: selectedPathBefore, in: updatedTree)
                self.currentNodeID = resolvedCurrent
                self.selectedNodeID = resolvedSelected
                self.navigationHistory = [resolvedCurrent]
                self.historyIndex = 0
                self.recomputeInsights()
            } catch {
                self.recomputeInsights()
            }
        }
    }

    private static func nearestSurvivingNodeID(for path: String, in tree: ScanTree) -> NodeID {
        var cursor = ScanTree.normalizePath(path)
        let rootNorm = ScanTree.normalizePath(tree.rootPath)
        while !cursor.isEmpty {
            if let hit = tree.findNode(byPath: cursor) {
                return hit
            }
            if cursor == rootNorm || cursor == "/" {
                break
            }
            let parent = (cursor as NSString).deletingLastPathComponent
            if parent == cursor { break }
            cursor = parent
        }
        return tree.rootID
    }

    func togglePause() {
        guard isScanning, let control = scanControl else { return }
        if control.isPaused {
            control.resume()
            isPaused = false
        } else {
            control.pause()
            isPaused = true
        }
    }

    func cancelScan() {
        scanControl?.cancel()
    }

    private func finishScan(with tree: ScanTree) {
        self.scanTree = tree
        self.latestPartialTree = nil
        self.isScanning = false
        self.isPaused = false
        self.scanProgress = nil
        self.currentNodeID = tree.rootID
        self.selectedNodeID = tree.rootID
        self.navigationHistory = [tree.rootID]
        self.historyIndex = 0
        self.pendingChangedPaths.removeAll()
        self.recomputeInsights()
        self.startWatchingChanges(at: tree.rootPath)
    }

    private func startWatchingChanges(at rootPath: String) {
        stopWatchingChanges()
        let normalizedRoot = ScanTree.normalizePath(rootPath)
        let appSupportReclaim = ScanTree.normalizePath(
            (fileSystem.homeDirectoryPath as NSString).appendingPathComponent(
                "Library/Application Support/Reclaim")
        )
        let trashPath = ScanTree.normalizePath(
            (fileSystem.homeDirectoryPath as NSString).appendingPathComponent(".Trash")
        )

        fsWatcherTask = Task { [weak self] in
            let watcher = MacOSFSEventsWatcher()
            let stream = watcher.watchChanges(at: normalizedRoot)
            for await event in stream {
                if Task.isCancelled { break }
                let filtered = event.paths.compactMap { raw -> String? in
                    let p = ScanTree.normalizePath(raw)
                    if p == appSupportReclaim || p.hasPrefix(appSupportReclaim + "/") {
                        return nil
                    }
                    if p == trashPath || p.hasPrefix(trashPath + "/") {
                        return nil
                    }
                    return p
                }
                guard !filtered.isEmpty else { continue }
                await MainActor.run { [weak self] in
                    guard let self, !self.isScanning else { return }
                    self.pendingChangedPaths.formUnion(filtered)
                }
            }
        }
    }

    private func stopWatchingChanges() {
        fsWatcherTask?.cancel()
        fsWatcherTask = nil
    }

    // MARK: - Navigation & Selection

    func drillInto(_ nodeID: NodeID) {
        guard let tree = scanTree, let node = tree.node(id: nodeID), node.isDirectory,
            !node.isSymlink
        else {
            selectNode(nodeID)
            return
        }
        guard nodeID != currentNodeID else { return }

        if historyIndex >= 0 && historyIndex + 1 < navigationHistory.count {
            navigationHistory.removeSubrange((historyIndex + 1)...)
        }
        navigationHistory.append(nodeID)
        historyIndex = navigationHistory.count - 1
        currentNodeID = nodeID
        selectedNodeID = nodeID
        syncQuickLookIfVisible()
    }

    func navigateUp() {
        guard let tree = scanTree,
            let current = tree.node(id: currentNodeID),
            current.parent != invalidNodeID,
            currentNodeID != tree.rootID
        else { return }
        drillInto(current.parent)
    }

    func navigateBack() {
        guard canNavigateBack else { return }
        historyIndex -= 1
        let target = navigationHistory[historyIndex]
        currentNodeID = target
        selectedNodeID = target
        syncQuickLookIfVisible()
    }

    func navigateForward() {
        guard canNavigateForward else { return }
        historyIndex += 1
        let target = navigationHistory[historyIndex]
        currentNodeID = target
        selectedNodeID = target
        syncQuickLookIfVisible()
    }

    func selectNode(_ nodeID: NodeID) {
        selectedNodeID = nodeID
        syncQuickLookIfVisible()
    }

    func openInPage(_ selection: SidebarSelection) {
        if !sidebarSelection.isInPageUtility {
            previousNonUtilitySelection = sidebarSelection
        }
        sidebarSelection = selection
    }

    func navigateBackFromInPageSection() {
        if !previousNonUtilitySelection.isInPageUtility {
            sidebarSelection = previousNonUtilitySelection
        } else {
            sidebarSelection = scanTree != nil ? .volume(selectedVolumePath) : .home
        }
    }

    func jumpToNodeInExplorer(_ nodeID: NodeID) {
        guard let tree = scanTree, let node = tree.node(id: nodeID) else { return }
        let targetDir =
            node.isDirectory ? nodeID : (node.parent != invalidNodeID ? node.parent : tree.rootID)
        sidebarSelection = .volume(selectedVolumePath)
        if targetDir != currentNodeID {
            drillInto(targetDir)
        }
        selectNode(nodeID)
    }

    func requestSearchFocus() {
        searchFocusTrigger += 1
    }

    func toggleQuickLookForSelection() {
        guard let path = selectedPath else { return }
        QuickLookCoordinator.shared.togglePreview(for: path)
    }

    private func syncQuickLookIfVisible() {
        if QuickLookCoordinator.shared.isVisible, let path = selectedPath {
            QuickLookCoordinator.shared.updatePreview(for: path)
        }
    }

    // MARK: - Insights, Duplicates & Similar Photos

    func recomputeInsights() {
        insightsTask?.cancel()
        guard let tree = scanTree else {
            smartCategories = []
            ruleEvaluation = nil
            systemDataBreakdown = nil
            return
        }

        let homePath = fileSystem.homeDirectoryPath
        let largeBytes = UInt64(max(10, largeFileThresholdMB)) * 1_000_000
        let oldDays = max(7, oldFileThresholdDays)
        let evaluator = self.ruleEvaluator
        let fs = self.fileSystem
        let ignored = self.ignoredPaths
        let volInfo = self.selectedVolumeInfo
        let snaps = self.localSnapshots

        insightsTask = Task.detached(priority: .utility) { [weak self] in
            let categories = ScanQueryEngine.computeSmartCategories(
                tree: tree,
                homePath: homePath,
                largeThresholdBytes: largeBytes,
                oldThresholdDays: oldDays
            )
            let evaluation = evaluator.evaluate(
                tree: tree,
                ignoredRuleIDs: [],
                ignoredPaths: ignored
            )
            let explainer = SystemDataExplainer()
            let breakdown = explainer.explain(
                tree: tree,
                fileSystem: fs,
                volumeInfo: volInfo,
                snapshots: snaps
            )
            if Task.isCancelled { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.smartCategories = categories
                self.ruleEvaluation = evaluation
                self.systemDataBreakdown = breakdown
                self.shared.updateWidgetSnapshot(
                    safeReclaimableBytes: evaluation.totalSafeReclaimableBytes)
            }
        }
    }

    func runDuplicatesScan() {
        duplicatesTask?.cancel()
        guard let tree = scanTree else { return }
        isFindingDuplicates = true
        let fs = self.fileSystem

        duplicatesTask = Task.detached(priority: .utility) { [weak self] in
            let groups = await ScanQueryEngine.findDuplicates(in: tree, fileSystem: fs)
            if Task.isCancelled { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.duplicateGroups = groups
                self.isFindingDuplicates = false
                if let idx = self.smartCategories.firstIndex(where: { $0.category == .duplicates })
                {
                    let wasted = groups.reduce(UInt64(0)) { $0 &+ $1.wastedBytes }
                    let allIDs = groups.flatMap(\.nodeIDs)
                    self.smartCategories[idx] = SmartCategorySummary(
                        category: .duplicates,
                        title: SmartCategoryKind.duplicates.displayTitle,
                        totalBytes: wasted,
                        itemCount: groups.count,
                        nodeIDs: allIDs
                    )
                }
            }
        }
    }

    func runSimilarPhotosScan() {
        similarPhotosTask?.cancel()
        guard let tree = scanTree else { return }
        isFindingSimilarPhotos = true
        let hasher = shared.imageHashProvider

        similarPhotosTask = Task.detached(priority: .utility) { [weak self] in
            let groups = await ScanQueryEngine.findSimilarPhotos(
                in: tree,
                imageHasher: hasher
            )
            if Task.isCancelled { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.similarPhotoGroups = groups
                self.isFindingSimilarPhotos = false
            }
        }
    }

    func explainRule(for path: String) -> CleanupRule? {
        guard let tree = activeTree else { return nil }
        return ruleEvaluator.explainPath(path, in: tree)
    }

    func ownerApp(for path: String) -> String? {
        fileSystem.ownerAppName(for: path)
    }

    // MARK: - Collector Actions

    func syncCollectorState() async {
        await shared.syncCollectorState()
    }

    func addToCollector(nodeID: NodeID) {
        guard let tree = activeTree, let node = tree.node(id: nodeID) else { return }
        let path = tree.path(of: nodeID)
        let name = nodeID == tree.rootID ? path : tree.name(of: nodeID)

        if path.lowercased().hasSuffix(".app") {
            openInPage(.appUninstall(path))
            return
        }

        let matchedRule = ruleEvaluator.explainPath(path, in: tree)
        let risk = matchedRule?.riskLevel ?? .review
        let reason = matchedRule?.explanation ?? "Selected manually from disk explorer"
        let regen = matchedRule?.regenerationInfo ?? ""
        let owner = matchedRule?.ownerAppHint ?? fileSystem.ownerAppName(for: path)

        let item = CollectorItem(
            nodeID: nodeID,
            path: path,
            name: name,
            allocatedSize: node.allocatedSize,
            riskLevel: risk,
            reason: reason,
            regenerationInfo: regen,
            ownerApp: owner,
            isExplicitSelection: true
        )

        Task { [weak self] in
            guard let self else { return }
            await collectorManager.add(item)
            await syncCollectorState()
            showToast("Added \(name) to Collector")
        }
    }

    func addPathsToCollector(
        _ paths: [(
            path: String, name: String, size: UInt64, nodeID: NodeID?, risk: RiskLevel,
            reason: String
        )]
    ) {
        let items = paths.map { entry in
            CollectorItem(
                nodeID: entry.nodeID,
                path: entry.path,
                name: entry.name,
                allocatedSize: entry.size,
                riskLevel: entry.risk,
                reason: entry.reason,
                isExplicitSelection: true
            )
        }
        Task { [weak self] in
            guard let self else { return }
            await collectorManager.add(contentsOf: items)
            await syncCollectorState()
            showToast("Added \(items.count) item\(items.count == 1 ? "" : "s") to Collector")
        }
    }

    func addSuggestionToCollector(_ suggestion: CleanupSuggestion, itemIDs: Set<NodeID>? = nil) {
        let selectedItems = suggestion.items.filter { item in
            guard let itemIDs else { return true }
            return itemIDs.contains(item.nodeID)
        }
        guard !selectedItems.isEmpty else { return }

        let collectorEntries = selectedItems.map { item in
            CollectorItem(
                nodeID: item.nodeID,
                path: item.path,
                name: item.name,
                allocatedSize: item.allocatedSize,
                riskLevel: suggestion.rule.riskLevel,
                reason: suggestion.rule.explanation,
                regenerationInfo: suggestion.rule.regenerationInfo,
                ownerApp: item.ownerApp ?? suggestion.rule.ownerAppHint,
                isExplicitSelection: true
            )
        }

        Task { [weak self] in
            guard let self else { return }
            await collectorManager.add(contentsOf: collectorEntries)
            await syncCollectorState()
            showToast(
                "Staged \(collectorEntries.count) item\(collectorEntries.count == 1 ? "" : "s") from \(suggestion.rule.title)"
            )
        }
    }

    func addAllSafeSuggestions() {
        guard let evaluation = ruleEvaluation else { return }
        let safeSuggestions = evaluation.suggestions.filter {
            $0.rule.riskLevel == .safe && $0.canDeleteDirectly
        }
        var entries: [CollectorItem] = []
        for suggestion in safeSuggestions {
            for item in suggestion.items {
                entries.append(
                    CollectorItem(
                        nodeID: item.nodeID,
                        path: item.path,
                        name: item.name,
                        allocatedSize: item.allocatedSize,
                        riskLevel: suggestion.rule.riskLevel,
                        reason: suggestion.rule.explanation,
                        regenerationInfo: suggestion.rule.regenerationInfo,
                        ownerApp: item.ownerApp ?? suggestion.rule.ownerAppHint,
                        isExplicitSelection: false
                    )
                )
            }
        }
        guard !entries.isEmpty else {
            showToast("No safe direct-cleanup suggestions found")
            return
        }
        Task { [weak self] in
            guard let self else { return }
            await collectorManager.add(contentsOf: entries)
            await syncCollectorState()
            showToast(
                "Staged \(entries.count) safe items (\(formatBytes(evaluation.totalSafeReclaimableBytes)))"
            )
        }
    }

    func removeFromCollector(id: UUID) {
        Task { [weak self] in
            guard let self else { return }
            await collectorManager.remove(id: id)
            await syncCollectorState()
        }
    }

    func clearCollector() {
        Task { [weak self] in
            guard let self else { return }
            await collectorManager.removeAll()
            await syncCollectorState()
        }
    }

    func unignorePath(_ path: String) {
        Task { [weak self] in
            guard let self else { return }
            await collectorManager.unignorePath(path)
            await syncCollectorState()
            shared.notifyInsightsChanged()
        }
    }

    // MARK: - Exports & Diagnostics

    func exportCurrentScanCSV() {
        guard let tree = scanTree else {
            showToast("Complete a scan before exporting")
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "reclaim-scan-\(Self.filenameDateStamp()).csv"
        panel.title = "Export Scan as CSV"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task { [weak self] in
            do {
                try await Task.detached(priority: .userInitiated) {
                    let csv = ScanExporter.exportCSV(tree: tree)
                    try csv.write(to: url, atomically: true, encoding: .utf8)
                }.value
                self?.showToast("Exported CSV to \(url.lastPathComponent)")
            } catch {
                self?.showToast("CSV export failed: \(error.localizedDescription)")
            }
        }
    }

    func exportCurrentScanJSON() {
        guard let tree = scanTree else {
            showToast("Complete a scan before exporting")
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "reclaim-scan-\(Self.filenameDateStamp()).json"
        panel.title = "Export Scan as JSON"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task { [weak self] in
            do {
                try await Task.detached(priority: .userInitiated) {
                    let data = try ScanExporter.exportJSON(tree: tree, maxDepth: 4)
                    try data.write(to: url, options: .atomic)
                }.value
                self?.showToast("Exported JSON to \(url.lastPathComponent)")
            } catch {
                self?.showToast("JSON export failed: \(error.localizedDescription)")
            }
        }
    }
    func exportActionLogCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "reclaim-action-log-\(Self.filenameDateStamp()).csv"
        panel.title = "Export Action Log (CSV)"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task { [weak self] in
            guard let self else { return }
            let csv = await collectorManager.exportActionLogCSV()
            do {
                try csv.write(to: url, atomically: true, encoding: .utf8)
                showToast("Exported action log to \(url.lastPathComponent)")
            } catch {
                showToast("Failed to export action log: \(error.localizedDescription)")
            }
        }
    }

    func exportActionLogJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "reclaim-action-log-\(Self.filenameDateStamp()).json"
        panel.title = "Export Action Log (JSON)"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await collectorManager.exportActionLogJSON()
                try data.write(to: url, options: .atomic)
                showToast("Exported action log to \(url.lastPathComponent)")
            } catch {
                showToast("Failed to export action log: \(error.localizedDescription)")
            }
        }
    }

    func exportRedactedDiagnostics() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "reclaim-diagnostics-redacted-\(Self.filenameDateStamp()).json"
        panel.title = "Export Redacted Diagnostics"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let report = RedactedDiagnosticsReport(
            generatedAt: Date(),
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
                ?? "1.0",
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            fdaStatus: fdaStatus.rawValue,
            volumeCount: volumes.count,
            startupVolumeTotalBytes: startupVolume?.totalBytes ?? 0,
            startupVolumeAvailableBytes: startupVolume?.availableBytes ?? 0,
            startupVolumePurgeableBytes: startupVolume?.purgeableBytes ?? 0,
            localSnapshotsCount: localSnapshots.count,
            activeScanNodeCount: scanTree?.nodeCount ?? 0,
            activeScanAllocatedBytes: scanTree?.totalAllocatedSize ?? 0,
            activeScanDurationSeconds: scanTree?.durationSeconds ?? 0,
            unreadableAreasCount: scanTree?.unreadableAreas.count ?? 0,
            rulePackVersion: rulePack.version,
            ruleSuggestionsCount: ruleEvaluation?.suggestions.count ?? 0,
            actionLogEntriesCount: actionLog.count,
            note: "All user file paths, filenames, and personal identifiers are omitted."
        )

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(report)
            try data.write(to: url, options: .atomic)
            showToast("Exported redacted diagnostics")
        } catch {
            showToast("Diagnostics export failed: \(error.localizedDescription)")
        }
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        statusToastMessage = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled {
                self?.statusToastMessage = nil
            }
        }
    }

    private static func filenameDateStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}

private struct RedactedDiagnosticsReport: Codable, Sendable {
    let generatedAt: Date
    let appVersion: String
    let osVersion: String
    let fdaStatus: String
    let volumeCount: Int
    let startupVolumeTotalBytes: UInt64
    let startupVolumeAvailableBytes: UInt64
    let startupVolumePurgeableBytes: UInt64
    let localSnapshotsCount: Int
    let activeScanNodeCount: Int
    let activeScanAllocatedBytes: UInt64
    let activeScanDurationSeconds: TimeInterval
    let unreadableAreasCount: Int
    let rulePackVersion: String
    let ruleSuggestionsCount: Int
    let actionLogEntriesCount: Int
    let note: String
}
