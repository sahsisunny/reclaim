import Foundation
import ScannerCore

/// Structured JSON representation of a node exported from a `ScanTree`.
public struct ExportedScanNode: Sendable, Codable, Hashable {
    public let name: String
    public let path: String
    public let isDirectory: Bool
    public let allocatedBytes: UInt64
    public let logicalBytes: UInt64
    public let itemCount: UInt32
    public let modifiedAt: Date?
    public let children: [ExportedScanNode]

    public init(
        name: String,
        path: String,
        isDirectory: Bool,
        allocatedBytes: UInt64,
        logicalBytes: UInt64,
        itemCount: UInt32,
        modifiedAt: Date?,
        children: [ExportedScanNode]
    ) {
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.allocatedBytes = allocatedBytes
        self.logicalBytes = logicalBytes
        self.itemCount = itemCount
        self.modifiedAt = modifiedAt
        self.children = children
    }
}

/// Top-level JSON export envelope containing scan metadata and a depth-bounded node hierarchy.
public struct ExportedScanReport: Sendable, Codable {
    public let rootPath: String
    public let scannedAt: Date
    public let durationSeconds: TimeInterval
    public let totalAllocatedBytes: UInt64
    public let totalLogicalBytes: UInt64
    public let maxDepth: Int
    public let root: ExportedScanNode?

    public init(
        rootPath: String,
        scannedAt: Date,
        durationSeconds: TimeInterval,
        totalAllocatedBytes: UInt64,
        totalLogicalBytes: UInt64,
        maxDepth: Int,
        root: ExportedScanNode?
    ) {
        self.rootPath = rootPath
        self.scannedAt = scannedAt
        self.durationSeconds = durationSeconds
        self.totalAllocatedBytes = totalAllocatedBytes
        self.totalLogicalBytes = totalLogicalBytes
        self.maxDepth = maxDepth
        self.root = root
    }
}

/// Exports `ScanTree` snapshots to CSV and JSON formats for reporting and external analysis.
public enum ScanExporter {
    /// Exports nodes from `tree` in breadth-first order (children sorted by allocated size descending)
    /// as RFC 4180 CSV, capped at `maxNodes`.
    public static func exportCSV(tree: ScanTree, maxNodes: Int = 50_000) -> String {
        var lines: [String] = [
            "path,name,is_directory,allocated_bytes,logical_bytes,item_count,modified_at,depth"
        ]
        guard maxNodes > 0, tree.rootID != invalidNodeID, tree.node(id: tree.rootID) != nil else {
            return lines.joined(separator: "\n") + "\n"
        }

        var queue: [NodeID] = [tree.rootID]
        var cursor = 0
        var exportedCount = 0

        while cursor < queue.count && exportedCount < maxNodes {
            let nodeID = queue[cursor]
            cursor += 1

            guard let node = tree.node(id: nodeID) else { continue }
            let path = tree.path(of: nodeID)
            let name = nodeID == tree.rootID ? (lastPathComponent(of: tree.rootPath)) : tree.name(of: nodeID)
            let modifiedString = node.modificationTime > 0
                ? node.modificationDate.formatted(.iso8601)
                : ""

            let row = [
                csvEscape(path),
                csvEscape(name),
                node.isDirectory ? "true" : "false",
                String(node.allocatedSize),
                String(node.logicalSize),
                String(node.itemCount),
                csvEscape(modifiedString),
                String(node.depth)
            ].joined(separator: ",")

            lines.append(row)
            exportedCount += 1

            if node.isDirectory && exportedCount + (queue.count - cursor) < maxNodes {
                let sortedChildren = tree.children(of: nodeID).sorted { lhsID, rhsID in
                    let lhsSize = tree.node(id: lhsID)?.allocatedSize ?? 0
                    let rhsSize = tree.node(id: rhsID)?.allocatedSize ?? 0
                    if lhsSize != rhsSize { return lhsSize > rhsSize }
                    return tree.name(of: lhsID) < tree.name(of: rhsID)
                }
                queue.append(contentsOf: sortedChildren)
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// Exports a hierarchical JSON report of `tree` truncated at `maxDepth`.
    public static func exportJSON(tree: ScanTree, maxDepth: Int = 4) throws -> Data {
        let clampedDepth = max(0, maxDepth)
        let rootNode: ExportedScanNode?
        if tree.rootID != invalidNodeID && tree.node(id: tree.rootID) != nil {
            rootNode = buildExportNode(nodeID: tree.rootID, currentDepth: 0, maxDepth: clampedDepth, tree: tree)
        } else {
            rootNode = nil
        }

        let report = ExportedScanReport(
            rootPath: tree.rootPath,
            scannedAt: tree.scannedAt,
            durationSeconds: tree.durationSeconds,
            totalAllocatedBytes: tree.totalAllocatedSize,
            totalLogicalBytes: tree.totalLogicalSize,
            maxDepth: clampedDepth,
            root: rootNode
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(report)
    }

    // MARK: - Private Helpers

    private static func buildExportNode(
        nodeID: NodeID,
        currentDepth: Int,
        maxDepth: Int,
        tree: ScanTree
    ) -> ExportedScanNode? {
        guard let node = tree.node(id: nodeID) else { return nil }
        let path = tree.path(of: nodeID)
        let name = nodeID == tree.rootID ? lastPathComponent(of: tree.rootPath) : tree.name(of: nodeID)
        let modifiedDate: Date? = node.modificationTime > 0 ? node.modificationDate : nil

        let childExports: [ExportedScanNode]
        if currentDepth < maxDepth && node.isDirectory {
            let sortedIDs = tree.children(of: nodeID).sorted { lhsID, rhsID in
                let lhsSize = tree.node(id: lhsID)?.allocatedSize ?? 0
                let rhsSize = tree.node(id: rhsID)?.allocatedSize ?? 0
                if lhsSize != rhsSize { return lhsSize > rhsSize }
                return tree.name(of: lhsID) < tree.name(of: rhsID)
            }
            childExports = sortedIDs.compactMap {
                buildExportNode(nodeID: $0, currentDepth: currentDepth + 1, maxDepth: maxDepth, tree: tree)
            }
        } else {
            childExports = []
        }

        return ExportedScanNode(
            name: name,
            path: path,
            isDirectory: node.isDirectory,
            allocatedBytes: node.allocatedSize,
            logicalBytes: node.logicalSize,
            itemCount: node.itemCount,
            modifiedAt: modifiedDate,
            children: childExports
        )
    }

    private static func lastPathComponent(of path: String) -> String {
        if path == "/" { return "/" }
        return path.split(separator: "/").last.map(String.init) ?? path
    }

    private static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }
}
