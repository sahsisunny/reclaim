import Foundation
import ScannerCore

/// Compact summary metadata for a persisted disk scan snapshot.
public struct SavedScanMetadata: Sendable, Codable, Identifiable, Hashable {
    public let id: UUID
    public let title: String
    public let rootPath: String
    public let scannedAt: Date
    public let totalAllocatedBytes: UInt64
    public let totalLogicalBytes: UInt64
    public let fileCount: Int
    public let directoryCount: Int
    public let durationSeconds: TimeInterval

    public init(
        id: UUID = UUID(),
        title: String,
        rootPath: String,
        scannedAt: Date,
        totalAllocatedBytes: UInt64,
        totalLogicalBytes: UInt64,
        fileCount: Int,
        directoryCount: Int,
        durationSeconds: TimeInterval
    ) {
        self.id = id
        self.title = title
        self.rootPath = ScanTree.normalizePath(rootPath)
        self.scannedAt = scannedAt
        self.totalAllocatedBytes = totalAllocatedBytes
        self.totalLogicalBytes = totalLogicalBytes
        self.fileCount = fileCount
        self.directoryCount = directoryCount
        self.durationSeconds = durationSeconds
    }
}

/// Summary of a top-level node inside a saved snapshot for instant UI rendering without loading the full `ScanTree`.
public struct SnapshotNodeSummary: Sendable, Codable, Identifiable, Hashable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let allocatedSize: UInt64
    public let logicalSize: UInt64
    public let itemCount: UInt32
    public let isDirectory: Bool

    public init(
        name: String,
        path: String,
        allocatedSize: UInt64,
        logicalSize: UInt64,
        itemCount: UInt32,
        isDirectory: Bool
    ) {
        self.name = name
        self.path = path
        self.allocatedSize = allocatedSize
        self.logicalSize = logicalSize
        self.itemCount = itemCount
        self.isDirectory = isDirectory
    }
}

/// Compact persisted snapshot index record (`<id>.record.json`).
public struct SavedScanRecord: Sendable, Codable, Identifiable, Hashable {
    public var id: UUID { metadata.id }
    public let metadata: SavedScanMetadata
    public let topLevelChildren: [SnapshotNodeSummary]
    public let pathSizes: [String: UInt64]

    public init(
        metadata: SavedScanMetadata,
        topLevelChildren: [SnapshotNodeSummary],
        pathSizes: [String: UInt64]
    ) {
        self.metadata = metadata
        self.topLevelChildren = topLevelChildren
        self.pathSizes = pathSizes
    }
}

/// Historical storage usage point for timeline charts.
public struct TimelinePoint: Sendable, Codable, Identifiable, Hashable {
    public var id: UUID { snapshotID }
    public let snapshotID: UUID
    public let scannedAt: Date
    public let totalAllocatedBytes: UInt64
    public let totalLogicalBytes: UInt64
    public let title: String

    public init(
        snapshotID: UUID,
        scannedAt: Date,
        totalAllocatedBytes: UInt64,
        totalLogicalBytes: UInt64,
        title: String
    ) {
        self.snapshotID = snapshotID
        self.scannedAt = scannedAt
        self.totalAllocatedBytes = totalAllocatedBytes
        self.totalLogicalBytes = totalLogicalBytes
        self.title = title
    }
}

/// Errors thrown by `SnapshotStore`.
public enum SnapshotStoreError: Error, LocalizedError, Sendable {
    case snapshotNotFound(UUID)
    case corruptedSnapshot(UUID, String)
    case ioError(String)

    public var errorDescription: String? {
        switch self {
        case .snapshotNotFound(let id):
            "Snapshot \(id.uuidString) was not found."
        case .corruptedSnapshot(let id, let detail):
            "Snapshot \(id.uuidString) is corrupted: \(detail)"
        case .ioError(let message):
            "Snapshot I/O error: \(message)"
        }
    }
}

/// Persists scan snapshots as compact metadata records alongside full `ScanTree` files on disk.
public actor SnapshotStore {
    public let storageDirectory: URL

    private static let recordSuffix = ".record.json"
    private static let treeSuffix = ".tree.json"
    private static let maxCompactPathEntries = 2_000
    private static let compactSummaryDepth = 3

    public init(storageDirectory: URL? = nil) {
        if let storageDirectory {
            self.storageDirectory = storageDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.storageDirectory = appSupport
                .appendingPathComponent("Reclaim", isDirectory: true)
                .appendingPathComponent("Snapshots", isDirectory: true)
        }
    }

    /// Saves `tree` and returns its generated `SavedScanMetadata`.
    public func save(tree: ScanTree, title: String? = nil) async throws -> SavedScanMetadata {
        try ensureStorageDirectory()

        let id = UUID()
        let counts = Self.countNodes(in: tree)
        let resolvedTitle = Self.resolveTitle(explicitTitle: title, tree: tree)

        let metadata = SavedScanMetadata(
            id: id,
            title: resolvedTitle,
            rootPath: tree.rootPath,
            scannedAt: tree.scannedAt,
            totalAllocatedBytes: tree.totalAllocatedSize,
            totalLogicalBytes: tree.totalLogicalSize,
            fileCount: counts.files,
            directoryCount: counts.directories,
            durationSeconds: tree.durationSeconds
        )

        let topLevel = Self.buildTopLevelSummaries(tree: tree)
        let pathSizes = Self.buildCompactPathSizes(tree: tree)
        let record = SavedScanRecord(
            metadata: metadata,
            topLevelChildren: topLevel,
            pathSizes: pathSizes
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let recordData: Data
        let treeData: Data
        do {
            recordData = try encoder.encode(record)
            treeData = try encoder.encode(tree)
        } catch {
            throw SnapshotStoreError.ioError("Failed to encode snapshot: \(error.localizedDescription)")
        }

        let recordURL = recordFileURL(for: id)
        let treeURL = treeFileURL(for: id)

        do {
            try recordData.write(to: recordURL, options: .atomic)
            try treeData.write(to: treeURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: recordURL)
            try? FileManager.default.removeItem(at: treeURL)
            throw SnapshotStoreError.ioError("Failed to write snapshot files: \(error.localizedDescription)")
        }

        return metadata
    }

    /// Lists all saved snapshot metadata sorted by `scannedAt` descending (newest first).
    public func listSnapshots() async throws -> [SavedScanMetadata] {
        guard FileManager.default.fileExists(atPath: storageDirectory.path) else {
            return []
        }

        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(
                at: storageDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        } catch {
            throw SnapshotStoreError.ioError("Failed to list snapshots: \(error.localizedDescription)")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var results: [SavedScanMetadata] = []
        for url in contents where url.lastPathComponent.hasSuffix(Self.recordSuffix) {
            guard let data = try? Data(contentsOf: url),
                  let record = try? decoder.decode(SavedScanRecord.self, from: data) else {
                continue
            }
            results.append(record.metadata)
        }

        return results.sorted {
            if $0.scannedAt != $1.scannedAt {
                return $0.scannedAt > $1.scannedAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Loads the compact `SavedScanRecord` for `id`.
    public func loadRecord(id: UUID) async throws -> SavedScanRecord {
        let url = recordFileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SnapshotStoreError.snapshotNotFound(id)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(SavedScanRecord.self, from: data)
        } catch {
            throw SnapshotStoreError.corruptedSnapshot(id, error.localizedDescription)
        }
    }

    /// Loads the full `ScanTree` for `id`.
    public func loadTree(id: UUID) async throws -> ScanTree {
        let url = treeFileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SnapshotStoreError.snapshotNotFound(id)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(ScanTree.self, from: data)
        } catch {
            throw SnapshotStoreError.corruptedSnapshot(id, error.localizedDescription)
        }
    }

    /// Deletes both the compact record and full `ScanTree` for `id`.
    public func deleteSnapshot(id: UUID) async throws {
        let recordURL = recordFileURL(for: id)
        let treeURL = treeFileURL(for: id)
        let fm = FileManager.default

        let recordExists = fm.fileExists(atPath: recordURL.path)
        let treeExists = fm.fileExists(atPath: treeURL.path)

        guard recordExists || treeExists else {
            throw SnapshotStoreError.snapshotNotFound(id)
        }

        do {
            if recordExists {
                try fm.removeItem(at: recordURL)
            }
            if treeExists {
                try fm.removeItem(at: treeURL)
            }
        } catch {
            throw SnapshotStoreError.ioError("Failed to delete snapshot \(id.uuidString): \(error.localizedDescription)")
        }
    }

    /// Returns chronological timeline points for `forRootPath` within the last `days` days.
    public func timelinePoints(forRootPath: String, days: Int) async throws -> [TimelinePoint] {
        let normalizedRoot = ScanTree.normalizePath(forRootPath)
        let cutoff = Date().addingTimeInterval(-TimeInterval(max(0, days)) * 86_400.0)
        let all = try await listSnapshots()

        return all
            .filter { $0.rootPath == normalizedRoot && $0.scannedAt >= cutoff }
            .sorted { $0.scannedAt < $1.scannedAt }
            .map { meta in
                TimelinePoint(
                    snapshotID: meta.id,
                    scannedAt: meta.scannedAt,
                    totalAllocatedBytes: meta.totalAllocatedBytes,
                    totalLogicalBytes: meta.totalLogicalBytes,
                    title: meta.title
                )
            }
    }

    // MARK: - Private Helpers

    private func ensureStorageDirectory() throws {
        do {
            try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        } catch {
            throw SnapshotStoreError.ioError("Could not create snapshot directory: \(error.localizedDescription)")
        }
    }

    private func recordFileURL(for id: UUID) -> URL {
        storageDirectory.appendingPathComponent("\(id.uuidString)\(Self.recordSuffix)")
    }

    private func treeFileURL(for id: UUID) -> URL {
        storageDirectory.appendingPathComponent("\(id.uuidString)\(Self.treeSuffix)")
    }

    private static func resolveTitle(explicitTitle: String?, tree: ScanTree) -> String {
        if let explicitTitle {
            let trimmed = explicitTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        if tree.rootPath == "/" {
            return "Macintosh HD"
        }
        let last = tree.rootPath.split(separator: "/").last.map(String.init) ?? tree.rootPath
        return last.isEmpty ? tree.rootPath : last
    }

    private static func countNodes(in tree: ScanTree) -> (files: Int, directories: Int) {
        var files = 0
        var directories = 0
        for node in tree.nodes {
            if node.isDirectory {
                directories += 1
            } else {
                files += 1
            }
        }
        return (files, directories)
    }

    private static func buildTopLevelSummaries(tree: ScanTree) -> [SnapshotNodeSummary] {
        guard tree.rootID != invalidNodeID else { return [] }
        return tree.children(of: tree.rootID)
            .compactMap { childID -> SnapshotNodeSummary? in
                guard let node = tree.node(id: childID) else { return nil }
                return SnapshotNodeSummary(
                    name: tree.name(of: childID),
                    path: tree.path(of: childID),
                    allocatedSize: node.allocatedSize,
                    logicalSize: node.logicalSize,
                    itemCount: node.itemCount,
                    isDirectory: node.isDirectory
                )
            }
            .sorted {
                if $0.allocatedSize != $1.allocatedSize {
                    return $0.allocatedSize > $1.allocatedSize
                }
                return $0.path < $1.path
            }
    }

    private static func buildCompactPathSizes(tree: ScanTree) -> [String: UInt64] {
        guard tree.rootID != invalidNodeID, tree.node(id: tree.rootID) != nil else { return [:] }

        var collected: [(path: String, size: UInt64)] = []
        var stack: [(id: NodeID, depth: Int)] = [(tree.rootID, 0)]

        while let (nodeID, depth) = stack.popLast() {
            guard let node = tree.node(id: nodeID) else { continue }
            if depth > 0 {
                collected.append((tree.path(of: nodeID), node.allocatedSize))
            }
            if depth < Self.compactSummaryDepth && node.isDirectory {
                for childID in tree.children(of: nodeID) {
                    stack.append((childID, depth + 1))
                }
            }
        }

        collected.sort {
            if $0.size != $1.size { return $0.size > $1.size }
            return $0.path < $1.path
        }

        var map: [String: UInt64] = [:]
        for item in collected.prefix(Self.maxCompactPathEntries) {
            map[item.path] = item.size
        }
        return map
    }
}
