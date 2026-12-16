import Foundation
import PlatformAbstraction

/// Compact 32-bit index identifying a node in a `ScanTree`.
public typealias NodeID = Int32

/// Sentinel value representing an invalid or absent node identifier.
public let invalidNodeID: NodeID = -1

/// Bitfield describing filesystem attributes and scan state of a `ScanNode`.
public struct NodeFlags: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    public static let isDirectory = NodeFlags(rawValue: 1 << 0)
    public static let isSymlink = NodeFlags(rawValue: 1 << 1)
    public static let isPackage = NodeFlags(rawValue: 1 << 2)
    public static let isHidden = NodeFlags(rawValue: 1 << 3)
    public static let isCloudPlaceholder = NodeFlags(rawValue: 1 << 4)
    public static let isCloneOrSparse = NodeFlags(rawValue: 1 << 5)
    public static let isUnreadable = NodeFlags(rawValue: 1 << 6)
}

/// Compact fixed-size representation of a scanned filesystem node (< 100 bytes).
public struct ScanNode: Sendable, Hashable, Codable {
    public var allocatedSize: UInt64
    public var logicalSize: UInt64
    public var nameID: UInt32
    public var parent: NodeID
    public var firstChild: NodeID
    public var nextSibling: NodeID
    public var itemCount: UInt32
    public var modificationTime: Int32
    public var lastAccessTime: Int32
    public var flags: NodeFlags
    public var depth: UInt16
    public var kind: FileKind

    public init(
        nameID: UInt32,
        parent: NodeID = invalidNodeID,
        firstChild: NodeID = invalidNodeID,
        nextSibling: NodeID = invalidNodeID,
        allocatedSize: UInt64 = 0,
        logicalSize: UInt64 = 0,
        itemCount: UInt32 = 0,
        modificationTime: Int32 = 0,
        lastAccessTime: Int32 = 0,
        flags: NodeFlags = [],
        kind: FileKind = .other,
        depth: UInt16 = 0
    ) {
        self.allocatedSize = allocatedSize
        self.logicalSize = logicalSize
        self.nameID = nameID
        self.parent = parent
        self.firstChild = firstChild
        self.nextSibling = nextSibling
        self.itemCount = itemCount
        self.modificationTime = modificationTime
        self.lastAccessTime = lastAccessTime
        self.flags = flags
        self.depth = depth
        self.kind = kind
    }

    public var isDirectory: Bool { flags.contains(.isDirectory) }
    public var isSymlink: Bool { flags.contains(.isSymlink) }
    public var isPackage: Bool { flags.contains(.isPackage) }
    public var isHidden: Bool { flags.contains(.isHidden) }
    public var isCloudPlaceholder: Bool { flags.contains(.isCloudPlaceholder) }
    public var isCloneOrSparse: Bool { flags.contains(.isCloneOrSparse) }
    public var isUnreadable: Bool { flags.contains(.isUnreadable) }

    public var modificationDate: Date {
        Date(timeIntervalSince1970: TimeInterval(modificationTime))
    }

    public var lastAccessDate: Date {
        Date(timeIntervalSince1970: TimeInterval(lastAccessTime))
    }
}

/// Interned string storage for compact node names across large directory trees.
public struct StringPool: Sendable, Hashable, Codable {
    private var strings: [String]
    private var lookup: [String: UInt32]

    public init() {
        self.strings = [""]
        self.lookup = ["": 0]
    }

    public var count: Int { strings.count }

    /// Interns `string` and returns its stable 32-bit identifier.
    @discardableResult
    public mutating func intern(_ string: String) -> UInt32 {
        if let existing = lookup[string] {
            return existing
        }
        let id = UInt32(strings.count)
        strings.append(string)
        lookup[string] = id
        return id
    }

    /// Returns the string associated with `id`, or an empty string if out of bounds.
    public func string(for id: UInt32) -> String {
        let index = Int(id)
        guard index >= 0 && index < strings.count else {
            return ""
        }
        return strings[index]
    }

    /// Drops the reverse-lookup dictionary to reduce snapshot memory footprint after tree construction.
    public mutating func compactLookup() {
        lookup.removeAll(keepingCapacity: false)
    }

    private enum CodingKeys: String, CodingKey {
        case strings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try container.decode([String].self, forKey: .strings)
        self.strings = decoded.isEmpty ? [""] : decoded
        self.lookup = [:]
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(strings, forKey: .strings)
    }

    public static func == (lhs: StringPool, rhs: StringPool) -> Bool {
        lhs.strings == rhs.strings
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(strings)
    }
}

/// Immutable, `Sendable` snapshot of a scanned directory hierarchy.
public struct ScanTree: Sendable, Codable {
    public let rootID: NodeID
    public let rootPath: String
    public let nodes: [ScanNode]
    public let stringPool: StringPool
    public let unreadableAreas: [UnreadableArea]
    public let scannedAt: Date
    public let durationSeconds: TimeInterval

    public init(
        rootID: NodeID,
        rootPath: String,
        nodes: [ScanNode],
        stringPool: StringPool,
        unreadableAreas: [UnreadableArea] = [],
        scannedAt: Date = Date(),
        durationSeconds: TimeInterval = 0
    ) {
        self.rootID = rootID
        self.rootPath = Self.normalizePath(rootPath)
        self.nodes = nodes
        self.stringPool = stringPool
        self.unreadableAreas = unreadableAreas
        self.scannedAt = scannedAt
        self.durationSeconds = durationSeconds
    }

    /// Total number of nodes stored in the tree.
    public var nodeCount: Int { nodes.count }

    /// Total allocated bytes under `rootID`.
    public var totalAllocatedSize: UInt64 {
        node(id: rootID)?.allocatedSize ?? 0
    }

    /// Total logical bytes under `rootID`.
    public var totalLogicalSize: UInt64 {
        node(id: rootID)?.logicalSize ?? 0
    }

    /// Returns the `ScanNode` at `id`, or `nil` if `id` is invalid or out of range.
    public func node(id: NodeID) -> ScanNode? {
        guard id >= 0 else { return nil }
        let idx = Int(id)
        guard idx < nodes.count else { return nil }
        return nodes[idx]
    }

    /// Returns direct child `NodeID`s of `nodeID` in insertion order.
    public func children(of nodeID: NodeID) -> [NodeID] {
        guard let parent = node(id: nodeID) else { return [] }
        var result: [NodeID] = []
        var cursor = parent.firstChild
        while cursor != invalidNodeID {
            result.append(cursor)
            guard let child = node(id: cursor) else { break }
            cursor = child.nextSibling
        }
        return result
    }

    /// Returns the basename of `nodeID`.
    public func name(of nodeID: NodeID) -> String {
        guard let item = node(id: nodeID) else { return "" }
        return stringPool.string(for: item.nameID)
    }

    /// Reconstructs the full filesystem path of `nodeID`.
    public func path(of nodeID: NodeID) -> String {
        guard let target = node(id: nodeID) else { return "" }
        if nodeID == rootID || target.parent == invalidNodeID {
            return rootPath
        }

        var components: [String] = []
        var currentID = nodeID
        while currentID != invalidNodeID && currentID != rootID {
            guard let current = node(id: currentID) else { break }
            components.append(stringPool.string(for: current.nameID))
            currentID = current.parent
        }

        if components.isEmpty {
            return rootPath
        }

        let suffix = components.reversed().joined(separator: "/")
        if rootPath == "/" {
            return "/" + suffix
        }
        return rootPath + "/" + suffix
    }

    /// Resolves a filesystem path to its `NodeID` in the tree, if present.
    public func findNode(byPath path: String) -> NodeID? {
        guard rootID != invalidNodeID, node(id: rootID) != nil else { return nil }
        let normalized = Self.normalizePath(path)
        if normalized == rootPath {
            return rootID
        }

        let relative: Substring
        if rootPath == "/" {
            guard normalized.hasPrefix("/") else { return nil }
            relative = normalized.dropFirst()
        } else {
            let prefix = rootPath + "/"
            guard normalized.hasPrefix(prefix) else { return nil }
            relative = normalized.dropFirst(prefix.count)
        }

        if relative.isEmpty {
            return rootID
        }

        var currentID = rootID
        for segment in relative.split(separator: "/", omittingEmptySubsequences: true) {
            let segmentString = String(segment)
            guard let parent = node(id: currentID) else { return nil }
            var childID = parent.firstChild
            var matched: NodeID = invalidNodeID
            while childID != invalidNodeID {
                guard let child = node(id: childID) else { break }
                if stringPool.string(for: child.nameID) == segmentString {
                    matched = childID
                    break
                }
                childID = child.nextSibling
            }
            guard matched != invalidNodeID else { return nil }
            currentID = matched
        }
        return currentID
    }

    /// Normalizes a POSIX path by stripping trailing slashes (preserving `"/"`).
    public static func normalizePath(_ path: String) -> String {
        guard path.count > 1 else { return path.isEmpty ? "/" : path }
        var trimmed = path
        while trimmed.count > 1 && trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    /// Converts a `TimeInterval` Unix timestamp into clamped `Int32` seconds.
    public static func clampedTimestamp(_ interval: TimeInterval) -> Int32 {
        if interval.isNaN || interval <= 0 {
            return 0
        }
        if interval >= TimeInterval(Int32.max) {
            return Int32.max
        }
        return Int32(interval)
    }
}
