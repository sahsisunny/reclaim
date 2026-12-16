import Foundation
import ScannerCore

/// Change classification for a path across two scan snapshots.
public enum DiffStatus: String, Sendable, Codable, Hashable, CaseIterable {
    case added
    case removed
    case grew
    case shrank
    case unchanged
}

/// Per-path size difference between an older and newer `ScanTree`.
public struct ScanDiffEntry: Sendable, Identifiable, Hashable, Codable {
    public let id: String
    public let path: String
    public let name: String
    public let previousBytes: UInt64
    public let currentBytes: UInt64
    public let deltaBytes: Int64
    public let status: DiffStatus

    public init(
        path: String,
        name: String,
        previousBytes: UInt64,
        currentBytes: UInt64,
        deltaBytes: Int64,
        status: DiffStatus
    ) {
        self.id = path
        self.path = path
        self.name = name
        self.previousBytes = previousBytes
        self.currentBytes = currentBytes
        self.deltaBytes = deltaBytes
        self.status = status
    }
}

/// Complete comparison report between two scan snapshots.
public struct ScanDiffSummary: Sendable, Codable {
    public let older: SavedScanMetadata
    public let newer: SavedScanMetadata
    public let netDeltaBytes: Int64
    public let entries: [ScanDiffEntry]

    public init(
        older: SavedScanMetadata,
        newer: SavedScanMetadata,
        netDeltaBytes: Int64,
        entries: [ScanDiffEntry]
    ) {
        self.older = older
        self.newer = newer
        self.netDeltaBytes = netDeltaBytes
        self.entries = entries
    }

    /// Entries that grew or were added, ordered by largest growth first.
    public var growthEntries: [ScanDiffEntry] {
        entries.filter { $0.deltaBytes > 0 }
    }

    /// Entries that shrank or were removed, ordered by largest reduction first.
    public var reductionEntries: [ScanDiffEntry] {
        entries.filter { $0.deltaBytes < 0 }
    }
}

/// Compares two `ScanTree` snapshots to identify space growth, shrinkage, additions, and removals.
public enum ScanComparator {
    /// Compares `older` and `newer` up to `maxDepth` levels below the root, returning entries sorted by
    /// absolute byte delta descending.
    public static func compare(
        older: ScanTree,
        olderMeta: SavedScanMetadata,
        newer: ScanTree,
        newerMeta: SavedScanMetadata,
        maxDepth: Int = 3
    ) -> ScanDiffSummary {
        let clampedDepth = max(0, maxDepth)
        let olderMap = collectNodes(in: older, maxDepth: clampedDepth)
        let newerMap = collectNodes(in: newer, maxDepth: clampedDepth)

        let allPaths = Set(olderMap.keys).union(newerMap.keys)
        var entries: [ScanDiffEntry] = []
        entries.reserveCapacity(allPaths.count)

        for path in allPaths {
            let oldNode = olderMap[path]
            let newNode = newerMap[path]

            let previousBytes = oldNode?.allocatedSize ?? 0
            let currentBytes = newNode?.allocatedSize ?? 0
            let delta = signedDelta(current: currentBytes, previous: previousBytes)
            let name = newNode?.name ?? oldNode?.name ?? lastPathComponent(of: path)

            let status: DiffStatus
            switch (oldNode, newNode) {
            case (nil, .some):
                status = .added
            case (.some, nil):
                status = .removed
            case (.some, .some):
                if currentBytes > previousBytes {
                    status = .grew
                } else if currentBytes < previousBytes {
                    status = .shrank
                } else {
                    status = .unchanged
                }
            case (nil, nil):
                continue
            }

            entries.append(
                ScanDiffEntry(
                    path: path,
                    name: name,
                    previousBytes: previousBytes,
                    currentBytes: currentBytes,
                    deltaBytes: delta,
                    status: status
                )
            )
        }

        entries.sort { lhs, rhs in
            let lhsMag = lhs.deltaBytes.magnitude
            let rhsMag = rhs.deltaBytes.magnitude
            if lhsMag != rhsMag {
                return lhsMag > rhsMag
            }
            if lhs.currentBytes != rhs.currentBytes {
                return lhs.currentBytes > rhs.currentBytes
            }
            return lhs.path < rhs.path
        }

        let netDelta = signedDelta(
            current: newer.totalAllocatedSize,
            previous: older.totalAllocatedSize
        )

        return ScanDiffSummary(
            older: olderMeta,
            newer: newerMeta,
            netDeltaBytes: netDelta,
            entries: entries
        )
    }

    // MARK: - Private Helpers

    private struct NodeSnapshot {
        let name: String
        let allocatedSize: UInt64
    }

    private static func collectNodes(in tree: ScanTree, maxDepth: Int) -> [String: NodeSnapshot] {
        guard tree.rootID != invalidNodeID, tree.node(id: tree.rootID) != nil else {
            return [:]
        }

        var result: [String: NodeSnapshot] = [:]
        var stack: [(id: NodeID, depth: Int)] = [(tree.rootID, 0)]

        while let (nodeID, depth) = stack.popLast() {
            guard let node = tree.node(id: nodeID) else { continue }
            if depth > 0 {
                let path = tree.path(of: nodeID)
                let name = tree.name(of: nodeID)
                result[path] = NodeSnapshot(name: name, allocatedSize: node.allocatedSize)
            }
            if depth < maxDepth && node.isDirectory {
                for childID in tree.children(of: nodeID) {
                    stack.append((childID, depth + 1))
                }
            }
        }

        return result
    }

    private static func signedDelta(current: UInt64, previous: UInt64) -> Int64 {
        if current >= previous {
            let diff = current - previous
            return diff >= UInt64(Int64.max) ? Int64.max : Int64(diff)
        } else {
            let diff = previous - current
            if diff >= UInt64(Int64.max) {
                return Int64.min
            }
            return -Int64(diff)
        }
    }

    private static func lastPathComponent(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}
