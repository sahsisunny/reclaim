import Foundation
import PlatformAbstraction

/// Quality-of-service / CPU priority tier for background disk scans.
public enum ScanQoS: String, Codable, Sendable, CaseIterable, Hashable {
    case background
    case utility
    case userInitiated

    public var taskPriority: TaskPriority {
        switch self {
        case .background: .background
        case .utility: .utility
        case .userInitiated: .userInitiated
        }
    }
}

/// Configuration controlling how `DiskScanner` traverses a filesystem tree.
public struct ScanConfiguration: Sendable, Hashable {
    public var rootPath: String
    public var skipOtherMounts: Bool
    public var exclusions: [String]
    public var expandPackages: Bool
    public var maxConcurrency: Int
    public var qos: ScanQoS
    public var emitPartialTrees: Bool
    public var partialTreeInterval: TimeInterval

    public init(
        rootPath: String,
        skipOtherMounts: Bool = true,
        exclusions: [String] = [],
        expandPackages: Bool = true,
        maxConcurrency: Int = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount / 2)),
        qos: ScanQoS = .utility,
        emitPartialTrees: Bool = true,
        partialTreeInterval: TimeInterval = 0.15
    ) {
        self.rootPath = rootPath
        self.skipOtherMounts = skipOtherMounts
        self.exclusions = exclusions
        self.expandPackages = expandPackages
        self.maxConcurrency = max(1, maxConcurrency)
        self.qos = qos
        self.emitPartialTrees = emitPartialTrees
        self.partialTreeInterval = max(0.05, partialTreeInterval)
    }
}

/// Progress snapshot emitted periodically during an active scan.
public struct ScanProgress: Sendable {
    public let scannedFiles: Int
    public let scannedDirectories: Int
    public let totalAllocatedBytes: UInt64
    public let currentPath: String
    public let elapsedSeconds: TimeInterval
    public let partialTree: ScanTree?
    public let isPaused: Bool

    public init(
        scannedFiles: Int,
        scannedDirectories: Int,
        totalAllocatedBytes: UInt64,
        currentPath: String,
        elapsedSeconds: TimeInterval,
        partialTree: ScanTree?,
        isPaused: Bool
    ) {
        self.scannedFiles = scannedFiles
        self.scannedDirectories = scannedDirectories
        self.totalAllocatedBytes = totalAllocatedBytes
        self.currentPath = currentPath
        self.elapsedSeconds = elapsedSeconds
        self.partialTree = partialTree
        self.isPaused = isPaused
    }
}

/// Events yielded by `DiskScanner.scanStream(configuration:control:)`.
public enum ScanEvent: Sendable {
    case progress(ScanProgress)
    case completed(ScanTree)
    case cancelled(ScanTree?)
    case failed(String)
}

/// Thread-safe handle allowing callers to pause, resume, or cancel an in-flight scan.
public final class ScanControl: @unchecked Sendable {
    private let lock = NSLock()
    private var paused = false
    private var cancelled = false
    private var pauseContinuations: [CheckedContinuation<Void, Error>] = []
    private var cancelHandlers: [UUID: @Sendable () -> Void] = [:]

    public init() {}

    public var isPaused: Bool {
        lock.withLock { paused }
    }

    public var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    public func pause() {
        lock.withLock {
            guard !cancelled else { return }
            paused = true
        }
    }

    public func resume() {
        let continuations: [CheckedContinuation<Void, Error>] = lock.withLock {
            paused = false
            let list = pauseContinuations
            pauseContinuations.removeAll()
            return list
        }
        for continuation in continuations {
            continuation.resume()
        }
    }

    public func cancel() {
        let (continuations, handlers): ([CheckedContinuation<Void, Error>], [@Sendable () -> Void]) = lock.withLock {
            cancelled = true
            paused = false
            let list = pauseContinuations
            pauseContinuations.removeAll()
            let activeHandlers = Array(cancelHandlers.values)
            cancelHandlers.removeAll()
            return (list, activeHandlers)
        }
        for continuation in continuations {
            continuation.resume(throwing: CancellationError())
        }
        for handler in handlers {
            handler()
        }
    }

    fileprivate func registerCancelHandler(_ handler: @escaping @Sendable () -> Void) -> UUID {
        let id = UUID()
        let shouldFireImmediately: Bool = lock.withLock {
            if cancelled {
                return true
            }
            cancelHandlers[id] = handler
            return false
        }
        if shouldFireImmediately {
            handler()
        }
        return id
    }

    fileprivate func unregisterCancelHandler(_ id: UUID) {
        lock.withLock {
            _ = cancelHandlers.removeValue(forKey: id)
        }
    }

    fileprivate func waitIfPaused() async throws {
        try Task.checkCancellation()
        let state: (isCancelled: Bool, isPaused: Bool) = lock.withLock {
            (cancelled, paused)
        }
        if state.isCancelled {
            throw CancellationError()
        }
        guard state.isPaused else { return }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let action: Int = lock.withLock {
                    if cancelled {
                        return 1
                    }
                    if !paused {
                        return 2
                    }
                    pauseContinuations.append(continuation)
                    return 0
                }
                if action == 1 {
                    continuation.resume(throwing: CancellationError())
                } else if action == 2 {
                    continuation.resume()
                }
            }
        } onCancel: {
            let continuations: [CheckedContinuation<Void, Error>] = lock.withLock {
                let list = pauseContinuations
                pauseContinuations.removeAll()
                return list
            }
            for continuation in continuations {
                continuation.resume(throwing: CancellationError())
            }
        }
    }
}

/// Parallel filesystem traversal engine producing compact `ScanTree` snapshots.
public final class DiskScanner: Sendable {
    private let fileSystem: any FileSystemProvider

    public init(fileSystem: any FileSystemProvider) {
        self.fileSystem = fileSystem
    }

    /// Scans `configuration.rootPath` in parallel and returns the final aggregated `ScanTree`.
    public func scan(
        configuration: ScanConfiguration,
        control: ScanControl? = nil,
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> ScanTree {
        try await Self.runScan(
            fileSystem: fileSystem,
            configuration: configuration,
            control: control,
            onProgress: onProgress,
            partialSink: nil
        )
    }

    /// Incrementally rescans only the minimal dirty directory subtrees affected by `changedPaths`,
    /// preserving untouched subtrees from `previousTree` and recomputing bottom-up aggregates.
    public func incrementalRescan(
        previousTree: ScanTree,
        changedPaths: Set<String>,
        configuration: ScanConfiguration,
        control: ScanControl? = nil
    ) async throws -> ScanTree {
        try Self.checkCancelled(control: control)
        guard !changedPaths.isEmpty else {
            return previousTree
        }
        guard previousTree.rootID != invalidNodeID,
              previousTree.node(id: previousTree.rootID) != nil else {
            return try await scan(configuration: configuration, control: control)
        }

        let startedAt = Date()
        let rootPath = previousTree.rootPath

        var dirtyDirs: Set<String> = []
        for rawPath in changedPaths {
            let normalized = ScanTree.normalizePath(rawPath)
            guard Self.isPath(normalized, insideOrEqualTo: rootPath) else {
                continue
            }
            let resolved = Self.resolveDirtyDirectory(
                for: normalized,
                in: previousTree,
                expandPackages: configuration.expandPackages,
                fileSystem: fileSystem
            )
            if resolved == rootPath {
                return try await scan(configuration: configuration, control: control)
            }
            dirtyDirs.insert(resolved)
        }

        guard !dirtyDirs.isEmpty else {
            return previousTree
        }

        // Collapse overlapping dirty directories so no dirty root is an ancestor of another.
        let sortedDirty = dirtyDirs.sorted {
            if $0.count != $1.count { return $0.count < $1.count }
            return $0 < $1
        }
        var minimalRoots: [String] = []
        for dir in sortedDirty {
            if minimalRoots.contains(where: { Self.isPath(dir, insideOrEqualTo: $0) }) {
                continue
            }
            minimalRoots.append(dir)
        }

        var replacedSubtrees: [String: ScanTree] = [:]
        var deletedDirs: Set<String> = []
        for dirPath in minimalRoots {
            try Self.checkCancelled(control: control)
            if fileSystem.exists(at: dirPath) {
                let subConfig = ScanConfiguration(
                    rootPath: dirPath,
                    skipOtherMounts: configuration.skipOtherMounts,
                    exclusions: configuration.exclusions,
                    expandPackages: configuration.expandPackages,
                    maxConcurrency: configuration.maxConcurrency
                )
                let subtree = try await scan(configuration: subConfig, control: control)
                replacedSubtrees[dirPath] = subtree
            } else {
                deletedDirs.insert(dirPath)
            }
        }

        try Self.checkCancelled(control: control)

        var rebuilder = IncrementalTreeRebuilder(expandPackages: configuration.expandPackages)
        rebuilder.rebuild(
            from: previousTree,
            oldNodeID: previousTree.rootID,
            oldPath: rootPath,
            parentID: invalidNodeID,
            depth: 0,
            replacedSubtrees: replacedSubtrees,
            deletedDirs: deletedDirs
        )

        ScanTreeBuilder.aggregateBottomUp(&rebuilder.nodes)
        rebuilder.stringPool.compactLookup()

        var mergedUnreadableByPath: [String: UnreadableArea] = [:]
        for area in previousTree.unreadableAreas {
            let insideDirty = minimalRoots.contains { Self.isPath(area.path, insideOrEqualTo: $0) }
            if !insideDirty {
                mergedUnreadableByPath[area.path] = area
            }
        }
        for dirPath in minimalRoots {
            if let subtree = replacedSubtrees[dirPath] {
                for area in subtree.unreadableAreas {
                    mergedUnreadableByPath[area.path] = area
                }
            }
        }
        let mergedUnreadable = mergedUnreadableByPath.values.sorted { $0.path < $1.path }

        let finishedAt = Date()
        return ScanTree(
            rootID: rebuilder.nodes.isEmpty ? invalidNodeID : 0,
            rootPath: rootPath,
            nodes: rebuilder.nodes,
            stringPool: rebuilder.stringPool,
            unreadableAreas: mergedUnreadable,
            scannedAt: finishedAt,
            durationSeconds: finishedAt.timeIntervalSince(startedAt)
        )
    }

    private static func isPath(_ path: String, insideOrEqualTo ancestor: String) -> Bool {
        if ancestor == "/" {
            return path.hasPrefix("/")
        }
        return path == ancestor || path.hasPrefix(ancestor + "/")
    }

    private static func parentPath(of path: String) -> String {
        guard path != "/" else { return "/" }
        guard let slashIndex = path.lastIndex(of: "/") else { return "/" }
        if slashIndex == path.startIndex {
            return "/"
        }
        return String(path[..<slashIndex])
    }

    private static func resolveDirtyDirectory(
        for path: String,
        in tree: ScanTree,
        expandPackages: Bool,
        fileSystem: any FileSystemProvider
    ) -> String {
        var candidate = path
        while true {
            if candidate == tree.rootPath {
                return tree.rootPath
            }
            if let nodeID = tree.findNode(byPath: candidate),
               let node = tree.node(id: nodeID),
               node.isDirectory,
               !node.isSymlink,
               (expandPackages || !node.isPackage) {
                var dirPath = candidate
                while !fileSystem.exists(at: dirPath) {
                    let parent = parentPath(of: dirPath)
                    if parent == tree.rootPath || parent == dirPath || fileSystem.exists(at: parent) {
                        break
                    }
                    dirPath = parent
                }
                return dirPath
            }
            let parent = parentPath(of: candidate)
            if parent == candidate {
                return tree.rootPath
            }
            candidate = parent
        }
    }

    /// Scans `configuration.rootPath` and yields throttled progress, completion, cancellation, or error events.
    public func scanStream(
        configuration: ScanConfiguration,
        control: ScanControl? = nil
    ) -> AsyncStream<ScanEvent> {
        let fileSystem = self.fileSystem
        return AsyncStream { continuation in
            let partialSink = PartialTreeSink()
            let task = Task(priority: configuration.qos.taskPriority) {
                do {
                    let tree = try await Self.runScan(
                        fileSystem: fileSystem,
                        configuration: configuration,
                        control: control,
                        onProgress: { progress in
                            continuation.yield(.progress(progress))
                        },
                        partialSink: partialSink
                    )
                    continuation.yield(.completed(tree))
                    continuation.finish()
                } catch is CancellationError {
                    continuation.yield(.cancelled(partialSink.latest()))
                    continuation.finish()
                } catch {
                    if control?.isCancelled == true || Task.isCancelled {
                        continuation.yield(.cancelled(partialSink.latest()))
                    } else {
                        continuation.yield(.failed(error.localizedDescription))
                    }
                    continuation.finish()
                }
            }

            let cancelToken = control?.registerCancelHandler {
                task.cancel()
            }

            continuation.onTermination = { _ in
                if let cancelToken {
                    control?.unregisterCancelHandler(cancelToken)
                }
                task.cancel()
            }
        }
    }

    private static func runScan(
        fileSystem: any FileSystemProvider,
        configuration: ScanConfiguration,
        control: ScanControl?,
        onProgress: (@Sendable (ScanProgress) -> Void)?,
        partialSink: PartialTreeSink?
    ) async throws -> ScanTree {
        let task = Task<ScanTree, Error>(priority: configuration.qos.taskPriority) {
            try await performScan(
                fileSystem: fileSystem,
                configuration: configuration,
                control: control,
                onProgress: onProgress,
                partialSink: partialSink
            )
        }

        let token = control?.registerCancelHandler {
            task.cancel()
        }
        defer {
            if let token {
                control?.unregisterCancelHandler(token)
            }
        }

        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private static func performScan(
        fileSystem: any FileSystemProvider,
        configuration: ScanConfiguration,
        control: ScanControl?,
        onProgress: (@Sendable (ScanProgress) -> Void)?,
        partialSink: PartialTreeSink?
    ) async throws -> ScanTree {
        try checkCancelled(control: control)

        let startedAt = Date()
        let normalizedRoot = ScanTree.normalizePath(configuration.rootPath)
        let rootMeta = try fileSystem.statItem(at: normalizedRoot)
        let rootDeviceID = rootMeta.deviceID
        let exclusionMatcher = ExclusionMatcher(patterns: configuration.exclusions)

        var builder = ScanTreeBuilder(rootPath: normalizedRoot, rootMetadata: rootMeta)
        let rootIsTraversable = rootMeta.isDirectory && !rootMeta.isSymlink && (configuration.expandPackages || !rootMeta.isPackage)

        if !rootIsTraversable {
            let tree = builder.buildSnapshot(
                scannedAt: startedAt,
                durationSeconds: Date().timeIntervalSince(startedAt),
                compactLookup: true
            )
            partialSink?.update(tree)
            return tree
        }

        var pendingDirs: [(nodeID: NodeID, path: String, depth: UInt16)] = [
            (0, normalizedRoot, 0)
        ]
        var nextPendingIndex = 0
        var lastProgressEmit = startedAt.addingTimeInterval(-1.0)
        var lastTreeSnapshotEmit = Date.distantPast
        let progressInterval: TimeInterval = 0.15
        let treeSnapshotInterval = configuration.partialTreeInterval

        func emitProgressIfNeeded(force: Bool, isPaused: Bool) {
            let now = Date()
            if !force && now.timeIntervalSince(lastProgressEmit) < progressInterval {
                return
            }
            lastProgressEmit = now

            let needsTreeSnapshot = onProgress != nil && configuration.emitPartialTrees && (
                force ||
                treeSnapshotInterval <= progressInterval ||
                now.timeIntervalSince(lastTreeSnapshotEmit) + 0.005 >= treeSnapshotInterval
            )
            var snapshot: ScanTree?
            if needsTreeSnapshot {
                lastTreeSnapshotEmit = now
                let built = builder.buildSnapshot(
                    scannedAt: startedAt,
                    durationSeconds: now.timeIntervalSince(startedAt),
                    compactLookup: false
                )
                partialSink?.update(built)
                snapshot = built
            }

            onProgress?(
                ScanProgress(
                    scannedFiles: builder.scannedFiles,
                    scannedDirectories: builder.scannedDirectories,
                    totalAllocatedBytes: builder.runningAllocatedBytes,
                    currentPath: builder.currentPath,
                    elapsedSeconds: now.timeIntervalSince(startedAt),
                    partialTree: snapshot,
                    isPaused: isPaused
                )
            )
        }

        try await withThrowingTaskGroup(of: DirectoryWorkResult.self) { group in
            let maxConcurrency = max(1, configuration.maxConcurrency)
            var inFlight = 0
            var processedDirs = 0

            func enqueueAvailable() throws {
                while inFlight < maxConcurrency && nextPendingIndex < pendingDirs.count {
                    try checkCancelled(control: control)
                    let item = pendingDirs[nextPendingIndex]
                    nextPendingIndex += 1
                    inFlight += 1
                    group.addTask(priority: configuration.qos.taskPriority) {
                        try checkCancelled(control: control)
                        if let control {
                            try await control.waitIfPaused()
                        }
                        try checkCancelled(control: control)
                        do {
                            let listing = try fileSystem.listDirectory(at: item.path)
                            return DirectoryWorkResult(
                                dirNodeID: item.nodeID,
                                dirPath: item.path,
                                dirDepth: item.depth,
                                listing: listing,
                                errorReason: nil
                            )
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            return DirectoryWorkResult(
                                dirNodeID: item.nodeID,
                                dirPath: item.path,
                                dirDepth: item.depth,
                                listing: nil,
                                errorReason: error.localizedDescription
                            )
                        }
                    }
                }
            }

            try enqueueAvailable()

            while let result = try await group.next() {
                inFlight -= 1
                processedDirs += 1
                try checkCancelled(control: control)

                builder.currentPath = result.dirPath

                if let errorReason = result.errorReason {
                    builder.markUnreadable(nodeID: result.dirNodeID, path: result.dirPath, reason: errorReason)
                } else if let listing = result.listing {
                    if let reason = listing.unreadableReason {
                        builder.markUnreadable(nodeID: result.dirNodeID, path: result.dirPath, reason: reason)
                    }

                    let childDepth = result.dirDepth < UInt16.max ? result.dirDepth + 1 : UInt16.max
                    for entry in listing.entries {
                        if configuration.skipOtherMounts &&
                            rootDeviceID != 0 &&
                            entry.deviceID != 0 &&
                            entry.deviceID != rootDeviceID {
                            continue
                        }

                        if fileSystem.isFirmlinkedDuplicate(path: entry.path, rootPath: normalizedRoot) {
                            continue
                        }

                        if exclusionMatcher.matches(name: entry.name, path: entry.path) {
                            continue
                        }

                        let childID = builder.appendEntry(
                            entry,
                            parentID: result.dirNodeID,
                            depth: childDepth,
                            expandPackages: configuration.expandPackages
                        )

                        let shouldDescend = entry.isDirectory &&
                            !entry.isSymlink &&
                            (configuration.expandPackages || !entry.isPackage)
                        if shouldDescend {
                            pendingDirs.append((childID, entry.path, childDepth))
                        }
                    }
                }

                // Periodically reclaim already-consumed prefix of the BFS queue.
                if nextPendingIndex > 4096 && nextPendingIndex * 2 >= pendingDirs.count {
                    pendingDirs.removeFirst(nextPendingIndex)
                    nextPendingIndex = 0
                }

                if control?.isPaused == true {
                    emitProgressIfNeeded(force: true, isPaused: true)
                    try await control?.waitIfPaused()
                } else {
                    emitProgressIfNeeded(force: false, isPaused: false)
                }

                // Yield periodically so other macOS apps and UI remain responsive during deep scans.
                if processedDirs % 64 == 0 {
                    await Task.yield()
                }

                try enqueueAvailable()
            }
        }

        try checkCancelled(control: control)

        let finishedAt = Date()
        let finalTree = builder.buildSnapshot(
            scannedAt: finishedAt,
            durationSeconds: finishedAt.timeIntervalSince(startedAt),
            compactLookup: true
        )
        partialSink?.update(finalTree)
        onProgress?(
            ScanProgress(
                scannedFiles: builder.scannedFiles,
                scannedDirectories: builder.scannedDirectories,
                totalAllocatedBytes: finalTree.totalAllocatedSize,
                currentPath: normalizedRoot,
                elapsedSeconds: finishedAt.timeIntervalSince(startedAt),
                partialTree: configuration.emitPartialTrees ? finalTree : nil,
                isPaused: false
            )
        )
        return finalTree
    }

    private static func checkCancelled(control: ScanControl?) throws {
        if Task.isCancelled || control?.isCancelled == true {
            throw CancellationError()
        }
    }
}

private struct DirectoryWorkResult: Sendable {
    let dirNodeID: NodeID
    let dirPath: String
    let dirDepth: UInt16
    let listing: DirectoryListing?
    let errorReason: String?
}

private final class PartialTreeSink: @unchecked Sendable {
    private let lock = NSLock()
    private var tree: ScanTree?

    func update(_ newTree: ScanTree) {
        lock.withLock {
            tree = newTree
        }
    }

    func latest() -> ScanTree? {
        lock.withLock { tree }
    }
}

private struct InodeKey: Hashable {
    let deviceID: UInt64
    let inode: UInt64
}

private struct ScanTreeBuilder {
    let rootPath: String
    var nodes: [ScanNode]
    var lastChild: [NodeID]
    var stringPool: StringPool
    var seenHardLinks: Set<InodeKey> = []
    var unreadableAreas: [UnreadableArea] = []
    var scannedFiles: Int = 0
    var scannedDirectories: Int = 0
    var runningAllocatedBytes: UInt64 = 0
    var currentPath: String

    init(rootPath: String, rootMetadata: FileEntryMetadata) {
        self.rootPath = rootPath
        self.currentPath = rootPath
        var pool = StringPool()
        let rootName = rootMetadata.name.isEmpty
            ? (rootPath == "/" ? "/" : URL(fileURLWithPath: rootPath).lastPathComponent)
            : rootMetadata.name
        let nameID = pool.intern(rootName)
        let flags = Self.makeFlags(from: rootMetadata)
        let rootNode = ScanNode(
            nameID: nameID,
            parent: invalidNodeID,
            firstChild: invalidNodeID,
            nextSibling: invalidNodeID,
            allocatedSize: rootMetadata.isDirectory ? 0 : (rootMetadata.isCloudPlaceholder ? 0 : rootMetadata.allocatedSize),
            logicalSize: rootMetadata.isDirectory ? 0 : rootMetadata.logicalSize,
            itemCount: rootMetadata.isDirectory ? 0 : 1,
            modificationTime: ScanTree.clampedTimestamp(rootMetadata.modificationDate),
            lastAccessTime: ScanTree.clampedTimestamp(rootMetadata.lastAccessDate),
            flags: flags,
            kind: rootMetadata.fileKindHint,
            depth: 0
        )
        self.stringPool = pool
        self.nodes = [rootNode]
        self.lastChild = [invalidNodeID]
        if rootMetadata.isDirectory {
            self.scannedDirectories = 1
        } else {
            self.scannedFiles = 1
            self.runningAllocatedBytes = rootNode.allocatedSize
        }
    }

    mutating func markUnreadable(nodeID: NodeID, path: String, reason: String) {
        let index = Int(nodeID)
        if index >= 0 && index < nodes.count {
            nodes[index].flags.insert(.isUnreadable)
        }
        unreadableAreas.append(UnreadableArea(path: path, reason: reason))
    }

    mutating func appendEntry(
        _ entry: FileEntryMetadata,
        parentID: NodeID,
        depth: UInt16,
        expandPackages: Bool
    ) -> NodeID {
        let nameID = stringPool.intern(entry.name)
        let flags = Self.makeFlags(from: entry)

        var allocated: UInt64 = 0
        var logical: UInt64 = 0
        let isExpandedDir = entry.isDirectory && !entry.isSymlink && (expandPackages || !entry.isPackage)

        if entry.isSymlink {
            allocated = 0
            logical = entry.logicalSize
            scannedFiles += 1
        } else if isExpandedDir {
            allocated = 0
            logical = 0
            scannedDirectories += 1
        } else {
            // Leaf file or collapsed package
            if entry.isCloudPlaceholder {
                allocated = 0
                logical = entry.logicalSize
            } else if !entry.isDirectory && entry.linkCount > 1 && entry.inode != 0 {
                let key = InodeKey(deviceID: entry.deviceID, inode: entry.inode)
                if seenHardLinks.insert(key).inserted {
                    allocated = entry.allocatedSize
                    logical = entry.logicalSize
                } else {
                    allocated = 0
                    logical = 0
                }
            } else {
                allocated = entry.allocatedSize
                logical = entry.logicalSize
            }
            scannedFiles += 1
            runningAllocatedBytes &+= allocated
        }

        let nodeID = NodeID(nodes.count)
        let node = ScanNode(
            nameID: nameID,
            parent: parentID,
            firstChild: invalidNodeID,
            nextSibling: invalidNodeID,
            allocatedSize: allocated,
            logicalSize: logical,
            itemCount: isExpandedDir ? 0 : 1,
            modificationTime: ScanTree.clampedTimestamp(entry.modificationDate),
            lastAccessTime: ScanTree.clampedTimestamp(entry.lastAccessDate),
            flags: flags,
            kind: entry.fileKindHint,
            depth: depth
        )

        nodes.append(node)
        lastChild.append(invalidNodeID)

        let parentIndex = Int(parentID)
        if nodes[parentIndex].firstChild == invalidNodeID {
            nodes[parentIndex].firstChild = nodeID
        } else {
            let tailIndex = Int(lastChild[parentIndex])
            nodes[tailIndex].nextSibling = nodeID
        }
        lastChild[parentIndex] = nodeID

        return nodeID
    }

    func buildSnapshot(scannedAt: Date, durationSeconds: TimeInterval, compactLookup: Bool) -> ScanTree {
        var aggregated = nodes
        Self.aggregateBottomUp(&aggregated)

        var pool = stringPool
        if compactLookup {
            pool.compactLookup()
        }

        return ScanTree(
            rootID: 0,
            rootPath: rootPath,
            nodes: aggregated,
            stringPool: pool,
            unreadableAreas: unreadableAreas,
            scannedAt: scannedAt,
            durationSeconds: durationSeconds
        )
    }

    /// Computes exact bottom-up sizes and item counts in O(N) assuming `parentID < childID`.
    static func aggregateBottomUp(_ nodes: inout [ScanNode]) {
        guard nodes.count > 1 else { return }
        for index in stride(from: nodes.count - 1, through: 1, by: -1) {
            let child = nodes[index]
            let parentIndex = Int(child.parent)
            guard parentIndex >= 0 && parentIndex < nodes.count else { continue }
            nodes[parentIndex].allocatedSize &+= child.allocatedSize
            nodes[parentIndex].logicalSize &+= child.logicalSize
            let addedItems: UInt32
            if child.isDirectory && !child.isSymlink && child.firstChild != invalidNodeID {
                addedItems = child.itemCount &+ 1
            } else {
                addedItems = 1
            }
            nodes[parentIndex].itemCount &+= addedItems
        }
    }

    private static func makeFlags(from entry: FileEntryMetadata) -> NodeFlags {
        var flags: NodeFlags = []
        if entry.isDirectory { flags.insert(.isDirectory) }
        if entry.isSymlink { flags.insert(.isSymlink) }
        if entry.isPackage { flags.insert(.isPackage) }
        if entry.isHidden { flags.insert(.isHidden) }
        if entry.isCloudPlaceholder { flags.insert(.isCloudPlaceholder) }
        if entry.isCloneOrSparse { flags.insert(.isCloneOrSparse) }
        return flags
    }
}

private struct IncrementalTreeRebuilder {
    var nodes: [ScanNode] = []
    var lastChild: [NodeID] = []
    var stringPool = StringPool()
    let expandPackages: Bool

    init(expandPackages: Bool) {
        self.expandPackages = expandPackages
    }

    mutating func rebuild(
        from previousTree: ScanTree,
        oldNodeID: NodeID,
        oldPath: String,
        parentID: NodeID,
        depth: UInt16,
        replacedSubtrees: [String: ScanTree],
        deletedDirs: Set<String>
    ) {
        if deletedDirs.contains(oldPath) {
            return
        }

        if let freshSubtree = replacedSubtrees[oldPath] {
            if freshSubtree.rootID != invalidNodeID {
                copySubtree(
                    from: freshSubtree,
                    sourceNodeID: freshSubtree.rootID,
                    parentID: parentID,
                    depth: depth
                )
            }
            return
        }

        guard let oldNode = previousTree.node(id: oldNodeID) else { return }
        let newID = appendNode(
            from: oldNode,
            name: previousTree.name(of: oldNodeID),
            parentID: parentID,
            depth: depth
        )

        let nextDepth = depth < UInt16.max ? depth + 1 : UInt16.max
        for childID in previousTree.children(of: oldNodeID) {
            let childName = previousTree.name(of: childID)
            let childPath = oldPath == "/" ? "/" + childName : oldPath + "/" + childName
            rebuild(
                from: previousTree,
                oldNodeID: childID,
                oldPath: childPath,
                parentID: newID,
                depth: nextDepth,
                replacedSubtrees: replacedSubtrees,
                deletedDirs: deletedDirs
            )
        }
    }

    private mutating func copySubtree(
        from sourceTree: ScanTree,
        sourceNodeID: NodeID,
        parentID: NodeID,
        depth: UInt16
    ) {
        guard let sourceNode = sourceTree.node(id: sourceNodeID) else { return }
        let newID = appendNode(
            from: sourceNode,
            name: sourceTree.name(of: sourceNodeID),
            parentID: parentID,
            depth: depth
        )
        let nextDepth = depth < UInt16.max ? depth + 1 : UInt16.max
        for childID in sourceTree.children(of: sourceNodeID) {
            copySubtree(from: sourceTree, sourceNodeID: childID, parentID: newID, depth: nextDepth)
        }
    }

    private mutating func appendNode(
        from sourceNode: ScanNode,
        name: String,
        parentID: NodeID,
        depth: UInt16
    ) -> NodeID {
        let nameID = stringPool.intern(name)
        let isExpandedDir = sourceNode.isDirectory &&
            !sourceNode.isSymlink &&
            (sourceNode.firstChild != invalidNodeID || !sourceNode.isPackage || expandPackages)

        let nodeID = NodeID(nodes.count)
        let copied = ScanNode(
            nameID: nameID,
            parent: parentID,
            firstChild: invalidNodeID,
            nextSibling: invalidNodeID,
            allocatedSize: isExpandedDir ? 0 : sourceNode.allocatedSize,
            logicalSize: isExpandedDir ? 0 : sourceNode.logicalSize,
            itemCount: isExpandedDir ? 0 : sourceNode.itemCount,
            modificationTime: sourceNode.modificationTime,
            lastAccessTime: sourceNode.lastAccessTime,
            flags: sourceNode.flags,
            kind: sourceNode.kind,
            depth: depth
        )

        nodes.append(copied)
        lastChild.append(invalidNodeID)

        if parentID != invalidNodeID {
            let parentIndex = Int(parentID)
            if nodes[parentIndex].firstChild == invalidNodeID {
                nodes[parentIndex].firstChild = nodeID
            } else {
                let tailIndex = Int(lastChild[parentIndex])
                nodes[tailIndex].nextSibling = nodeID
            }
            lastChild[parentIndex] = nodeID
        }

        return nodeID
    }
}

private struct ExclusionMatcher: Sendable {
    private enum Rule: Sendable {
        case exactOrPrefixPath(path: String, prefixWithSlash: String)
        case pathGlob(String)
        case exactName(String)
        case nameGlob(String)
    }

    private let rules: [Rule]

    init(patterns: [String]) {
        var parsed: [Rule] = []
        for raw in patterns {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let hasWildcard = trimmed.contains("*") || trimmed.contains("?")
            if trimmed.contains("/") {
                let normalized = ScanTree.normalizePath(trimmed)
                if hasWildcard {
                    parsed.append(.pathGlob(normalized))
                } else {
                    let prefix = normalized == "/" ? "/" : normalized + "/"
                    parsed.append(.exactOrPrefixPath(path: normalized, prefixWithSlash: prefix))
                }
            } else if hasWildcard {
                parsed.append(.nameGlob(trimmed))
            } else {
                parsed.append(.exactName(trimmed))
            }
        }
        self.rules = parsed
    }

    func matches(name: String, path: String) -> Bool {
        guard !rules.isEmpty else { return false }
        for rule in rules {
            switch rule {
            case .exactOrPrefixPath(let target, let prefix):
                if path == target || path.hasPrefix(prefix) {
                    return true
                }
            case .pathGlob(let pattern):
                if Self.globMatch(pattern: pattern, text: path) {
                    return true
                }
            case .exactName(let target):
                if name == target {
                    return true
                }
            case .nameGlob(let pattern):
                if Self.globMatch(pattern: pattern, text: name) {
                    return true
                }
            }
        }
        return false
    }

    /// Iterative glob matcher supporting `*` and `?` wildcards without backtracking blowup.
    private static func globMatch(pattern: String, text: String) -> Bool {
        let p = Array(pattern)
        let t = Array(text)
        var pi = 0
        var ti = 0
        var starIdx = -1
        var matchIdx = 0

        while ti < t.count {
            if pi < p.count && (p[pi] == "?" || p[pi] == t[ti]) {
                pi += 1
                ti += 1
            } else if pi < p.count && p[pi] == "*" {
                starIdx = pi
                matchIdx = ti
                pi += 1
            } else if starIdx != -1 {
                pi = starIdx + 1
                matchIdx += 1
                ti = matchIdx
            } else {
                return false
            }
        }

        while pi < p.count && p[pi] == "*" {
            pi += 1
        }
        return pi == p.count
    }
}
