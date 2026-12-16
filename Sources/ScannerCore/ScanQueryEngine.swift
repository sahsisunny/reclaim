import Foundation
import PlatformAbstraction

/// Sort criteria supported by the directory table and query engine.
public enum SortColumn: String, Sendable, CaseIterable, Codable {
    case name
    case allocatedSize
    case percentOfParent
    case items
    case modified
    case lastOpened
    case kind
}

/// Filter predicates for narrowing directory children or searching a subtree.
public struct ScanFilter: Sendable, Hashable, Codable {
    public var searchText: String
    public var minSize: UInt64?
    public var maxSize: UInt64?
    public var kinds: Set<FileKind>?
    public var olderThanDays: Int?
    public var notOpenedForDays: Int?
    public var includeHidden: Bool

    public init(
        searchText: String = "",
        minSize: UInt64? = nil,
        maxSize: UInt64? = nil,
        kinds: Set<FileKind>? = nil,
        olderThanDays: Int? = nil,
        notOpenedForDays: Int? = nil,
        includeHidden: Bool = true
    ) {
        self.searchText = searchText
        self.minSize = minSize
        self.maxSize = maxSize
        self.kinds = kinds
        self.olderThanDays = olderThanDays
        self.notOpenedForDays = notOpenedForDays
        self.includeHidden = includeHidden
    }
}

/// Built-in smart cleanup categories surfaced in the sidebar and overview.
public enum SmartCategoryKind: String, Sendable, CaseIterable, Codable, Identifiable {
    case largeFiles
    case oldAndUnused
    case downloads
    case duplicates
    case cachesAndLogs
    case developerData
    case appLeftovers
    case mailAndMessages
    case iosBackups
    case trash

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .largeFiles: "Large Files"
        case .oldAndUnused: "Old & Unused"
        case .downloads: "Downloads"
        case .duplicates: "Duplicates"
        case .cachesAndLogs: "Caches & Logs"
        case .developerData: "Developer Data"
        case .appLeftovers: "App Leftovers"
        case .mailAndMessages: "Mail & Messages"
        case .iosBackups: "iOS Backups"
        case .trash: "Trash"
        }
    }
}

/// Summary of items and disk space belonging to a smart category.
public struct SmartCategorySummary: Sendable, Hashable, Identifiable {
    public var id: SmartCategoryKind { category }
    public let category: SmartCategoryKind
    public let title: String
    public let totalBytes: UInt64
    public let itemCount: Int
    public let nodeIDs: [NodeID]

    public init(
        category: SmartCategoryKind,
        title: String,
        totalBytes: UInt64,
        itemCount: Int,
        nodeIDs: [NodeID]
    ) {
        self.category = category
        self.title = title
        self.totalBytes = totalBytes
        self.itemCount = itemCount
        self.nodeIDs = nodeIDs
    }
}

/// A set of byte-identical files detected in a `ScanTree`.
public struct DuplicateGroup: Sendable, Hashable, Identifiable {
    public let id: String
    public let sha256: String
    public let fileSize: UInt64
    public let nodeIDs: [NodeID]
    public let paths: [String]
    public let wastedBytes: UInt64

    public init(
        id: String? = nil,
        sha256: String,
        fileSize: UInt64,
        nodeIDs: [NodeID],
        paths: [String],
        wastedBytes: UInt64? = nil
    ) {
        self.id = id ?? sha256
        self.sha256 = sha256
        self.fileSize = fileSize
        self.nodeIDs = nodeIDs
        self.paths = paths
        let dupCount = nodeIDs.count > 1 ? UInt64(nodeIDs.count - 1) : 0
        self.wastedBytes = wastedBytes ?? (fileSize &* dupCount)
    }
}

/// A cluster of perceptually similar photos detected via 64-bit dHash Hamming distance.
public struct SimilarPhotoGroup: Sendable, Hashable, Identifiable {
    public let id: String
    public let nodeIDs: [NodeID]
    public let paths: [String]
    public let totalBytes: UInt64
    public let potentialSavingsBytes: UInt64
    public let maxHammingDistance: Int

    public init(
        id: String,
        nodeIDs: [NodeID],
        paths: [String],
        totalBytes: UInt64,
        potentialSavingsBytes: UInt64,
        maxHammingDistance: Int
    ) {
        self.id = id
        self.nodeIDs = nodeIDs
        self.paths = paths
        self.totalBytes = totalBytes
        self.potentialSavingsBytes = potentialSavingsBytes
        self.maxHammingDistance = maxHammingDistance
    }
}

/// Pure-Swift sorting, filtering, search, smart-category aggregation, and duplicate detection.
public enum ScanQueryEngine {
    public static func sortedChildren(
        of parentID: NodeID,
        in tree: ScanTree,
        sortBy: SortColumn,
        ascending: Bool,
        filter: ScanFilter? = nil
    ) -> [NodeID] {
        let children = tree.children(of: parentID)
        let referenceTime = tree.scannedAt

        let filtered: [NodeID]
        if let filter {
            filtered = children.filter { childID in
                guard let node = tree.node(id: childID) else { return false }
                return matches(nodeID: childID, node: node, in: tree, filter: filter, referenceDate: referenceTime)
            }
        } else {
            filtered = children
        }

        return sortNodeIDs(filtered, in: tree, sortBy: sortBy, ascending: ascending)
    }

    public static func search(
        in tree: ScanTree,
        under rootID: NodeID,
        filter: ScanFilter,
        limit: Int = 500
    ) -> [NodeID] {
        guard limit > 0, tree.node(id: rootID) != nil else { return [] }
        let referenceTime = tree.scannedAt
        var matchesList: [NodeID] = []

        var stack: [NodeID] = tree.children(of: rootID).reversed()
        while let currentID = stack.popLast() {
            guard let node = tree.node(id: currentID) else { continue }
            if !filter.includeHidden && node.isHidden {
                continue
            }

            if matches(nodeID: currentID, node: node, in: tree, filter: filter, referenceDate: referenceTime) {
                matchesList.append(currentID)
            }

            if node.isDirectory && !node.isSymlink && node.firstChild != invalidNodeID {
                let kids = tree.children(of: currentID)
                for kid in kids.reversed() {
                    stack.append(kid)
                }
            }
        }

        matchesList.sort { lhs, rhs in
            let leftSize = tree.node(id: lhs)?.allocatedSize ?? 0
            let rightSize = tree.node(id: rhs)?.allocatedSize ?? 0
            if leftSize != rightSize {
                return leftSize > rightSize
            }
            return lhs < rhs
        }

        if matchesList.count > limit {
            return Array(matchesList.prefix(limit))
        }
        return matchesList
    }

    public static func computeSmartCategories(
        tree: ScanTree,
        homePath: String,
        largeThresholdBytes: UInt64 = 500_000_000,
        oldThresholdDays: Int = 180
    ) -> [SmartCategorySummary] {
        let normalizedHome = ScanTree.normalizePath(homePath)
        let cutoffTime = ScanTree.clampedTimestamp(
            tree.scannedAt.timeIntervalSince1970 - TimeInterval(max(0, oldThresholdDays)) * 86_400
        )

        var largeNodeIDs: [NodeID] = []
        var oldNodeIDs: [NodeID] = []
        var developerNodeIDs: [NodeID] = []
        var seenDeveloperSet: Set<NodeID> = []

        let fixedDevRoots: Set<String> = [
            "\(normalizedHome)/Library/Developer/Xcode/DerivedData",
            "\(normalizedHome)/Library/Developer/Xcode/Archives",
            "\(normalizedHome)/Library/Developer/CoreSimulator",
            "\(normalizedHome)/Library/Developer/Xcode/iOS DeviceSupport",
            "\(normalizedHome)/.gradle",
            "\(normalizedHome)/.npm",
            "\(normalizedHome)/.cargo/registry",
            "\(normalizedHome)/Library/Caches/CocoaPods"
        ]
        let devFolderNames: Set<String> = [
            "node_modules", ".venv", "venv", ".build", "DerivedData"
        ]

        if tree.rootID != invalidNodeID && tree.node(id: tree.rootID) != nil {
            // Stack holds (nodeID, insideDeveloperRoot) so nested dev folders are not double-counted.
            var stack: [(id: NodeID, insideDev: Bool)] = [(tree.rootID, false)]
            while let entry = stack.popLast() {
                guard let node = tree.node(id: entry.id) else { continue }
                let isLeafFile = (!node.isDirectory || (node.isPackage && node.firstChild == invalidNodeID)) && !node.isSymlink

                if isLeafFile {
                    if node.allocatedSize >= largeThresholdBytes {
                        largeNodeIDs.append(entry.id)
                    }
                    let accessOrMod = node.lastAccessTime > 0 ? node.lastAccessTime : node.modificationTime
                    if node.allocatedSize > 0 && accessOrMod > 0 && accessOrMod <= cutoffTime {
                        oldNodeIDs.append(entry.id)
                    }
                }

                var nextInsideDev = entry.insideDev
                if !entry.insideDev && node.isDirectory && !node.isSymlink && entry.id != tree.rootID {
                    let nodeName = tree.name(of: entry.id)
                    let nodePath = tree.path(of: entry.id)
                    if fixedDevRoots.contains(nodePath) || devFolderNames.contains(nodeName) {
                        if seenDeveloperSet.insert(entry.id).inserted {
                            developerNodeIDs.append(entry.id)
                        }
                        nextInsideDev = true
                    }
                }

                if node.isDirectory && !node.isSymlink && node.firstChild != invalidNodeID {
                    for childID in tree.children(of: entry.id).reversed() {
                        stack.append((childID, nextInsideDev))
                    }
                }
            }
        }

        let downloadsIDs = directChildren(atPaths: ["\(normalizedHome)/Downloads"], in: tree)
        let trashIDs = directChildren(atPaths: ["\(normalizedHome)/.Trash"], in: tree)
        let iosBackupIDs = directChildren(
            atPaths: ["\(normalizedHome)/Library/Application Support/MobileSync/Backup"],
            in: tree
        )
        let mailMessagesIDs = directChildren(
            atPaths: [
                "\(normalizedHome)/Library/Mail",
                "\(normalizedHome)/Library/Messages/Attachments",
                "\(normalizedHome)/Library/Group Containers/group.com.apple.mail"
            ],
            in: tree
        )
        let cachesLogsIDs = directChildren(
            atPaths: [
                "\(normalizedHome)/Library/Caches",
                "/Library/Caches",
                "\(normalizedHome)/Library/Logs",
                "/Library/Logs",
                "/private/var/log"
            ],
            in: tree
        )
        let appLeftoverIDs = directChildren(
            atPaths: [
                "\(normalizedHome)/Library/Saved Application State",
                "\(normalizedHome)/Library/Containers",
                "\(normalizedHome)/Library/Application Support"
            ],
            in: tree,
            excludingNames: ["MobileSync", "CrashReporter"]
        )

        func makeSummary(_ kind: SmartCategoryKind, nodeIDs: [NodeID]) -> SmartCategorySummary {
            let sorted = sortNodeIDs(nodeIDs, in: tree, sortBy: .allocatedSize, ascending: false)
            let totalBytes = sorted.reduce(UInt64(0)) { acc, id in
                acc &+ (tree.node(id: id)?.allocatedSize ?? 0)
            }
            return SmartCategorySummary(
                category: kind,
                title: kind.displayTitle,
                totalBytes: totalBytes,
                itemCount: sorted.count,
                nodeIDs: sorted
            )
        }

        return [
            makeSummary(.largeFiles, nodeIDs: largeNodeIDs),
            makeSummary(.oldAndUnused, nodeIDs: oldNodeIDs),
            makeSummary(.downloads, nodeIDs: downloadsIDs),
            makeSummary(.duplicates, nodeIDs: []),
            makeSummary(.cachesAndLogs, nodeIDs: cachesLogsIDs),
            makeSummary(.developerData, nodeIDs: developerNodeIDs),
            makeSummary(.appLeftovers, nodeIDs: appLeftoverIDs),
            makeSummary(.mailAndMessages, nodeIDs: mailMessagesIDs),
            makeSummary(.iosBackups, nodeIDs: iosBackupIDs),
            makeSummary(.trash, nodeIDs: trashIDs)
        ]
    }

    /// Detects byte-identical duplicate files using a 3-stage pipeline:
    /// 1) size bucket -> 2) 4KB header SHA-256 -> 3) full-file streaming PureSHA256.
    public static func findDuplicates(
        in tree: ScanTree,
        fileSystem: any FileSystemProvider,
        minFileSize: UInt64 = 1_048_576,
        maxGroups: Int = 200
    ) async -> [DuplicateGroup] {
        guard maxGroups > 0 else { return [] }
        let threshold = max(1, minFileSize)

        // Stage 1: Group regular non-cloud, non-hardlink-duplicate files by byte size.
        var sizeBuckets: [UInt64: [NodeID]] = [:]
        for index in 0..<tree.nodes.count {
            let node = tree.nodes[index]
            guard !node.isDirectory,
                  !node.isSymlink,
                  !node.isCloudPlaceholder,
                  !node.isUnreadable,
                  node.allocatedSize > 0 else {
                continue
            }
            let effectiveSize = node.logicalSize > 0 ? node.logicalSize : node.allocatedSize
            guard effectiveSize >= threshold else { continue }
            sizeBuckets[effectiveSize, default: []].append(NodeID(index))
        }

        let candidateBuckets = sizeBuckets
            .filter { $0.value.count >= 2 }
            .sorted { lhs, rhs in
                let lw = lhs.key &* UInt64(lhs.value.count - 1)
                let rw = rhs.key &* UInt64(rhs.value.count - 1)
                if lw != rw { return lw > rw }
                return lhs.key > rhs.key
            }

        let partialReadSize = 4096
        let fullChunkSize = 1_048_576
        var groups: [DuplicateGroup] = []

        for (fileSize, nodeIDs) in candidateBuckets {
            if Task.isCancelled { break }

            // Stage 2: 4KB partial SHA-256
            var partialBuckets: [Data: [(id: NodeID, path: String)]] = [:]
            for nodeID in nodeIDs {
                if Task.isCancelled { break }
                let path = tree.path(of: nodeID)
                guard let headData = try? fileSystem.readBytes(at: path, offset: 0, count: partialReadSize),
                      !headData.isEmpty else {
                    continue
                }
                let headHash = PureSHA256.hash(headData)
                partialBuckets[headHash, default: []].append((nodeID, path))
            }

            for (headHash, candidates) in partialBuckets where candidates.count >= 2 {
                if Task.isCancelled { break }

                if fileSize <= UInt64(partialReadSize) {
                    let hex = hexString(from: headHash)
                    let ids = candidates.map(\.id)
                    let paths = candidates.map(\.path)
                    groups.append(
                        DuplicateGroup(
                            sha256: hex,
                            fileSize: fileSize,
                            nodeIDs: ids,
                            paths: paths
                        )
                    )
                    continue
                }

                // Stage 3: Full-file streaming SHA-256
                var fullBuckets: [String: [(id: NodeID, path: String)]] = [:]
                for candidate in candidates {
                    if Task.isCancelled { break }
                    guard let digest = streamSHA256Hex(
                        path: candidate.path,
                        fileSize: fileSize,
                        chunkSize: fullChunkSize,
                        fileSystem: fileSystem
                    ) else {
                        continue
                    }
                    fullBuckets[digest, default: []].append(candidate)
                }

                for (digest, matches) in fullBuckets where matches.count >= 2 {
                    let ids = matches.map(\.id)
                    let paths = matches.map(\.path)
                    groups.append(
                        DuplicateGroup(
                            sha256: digest,
                            fileSize: fileSize,
                            nodeIDs: ids,
                            paths: paths
                        )
                    )
                }
            }

            await Task.yield()
        }

        groups.sort {
            if $0.wastedBytes != $1.wastedBytes {
                return $0.wastedBytes > $1.wastedBytes
            }
            return $0.sha256 < $1.sha256
        }

        if groups.count > maxGroups {
            return Array(groups.prefix(maxGroups))
        }
        return groups
    }

    /// Detects perceptually similar images using 64-bit dHash and single-linkage clustering.
    public static func findSimilarPhotos(
        in tree: ScanTree,
        imageHasher: any PerceptualImageHashProvider,
        maxHammingDistance: Int = 8,
        minFileSize: UInt64 = 50_000,
        maxGroups: Int = 100
    ) async -> [SimilarPhotoGroup] {
        guard maxGroups > 0, maxHammingDistance >= 0 else { return [] }

        struct HashedImage {
            let nodeID: NodeID
            let path: String
            let size: UInt64
            let hash: UInt64
        }

        var hashedImages: [HashedImage] = []
        for index in 0..<tree.nodes.count {
            if Task.isCancelled { return [] }
            let node = tree.nodes[index]
            guard !node.isDirectory,
                  !node.isSymlink,
                  !node.isCloudPlaceholder,
                  !node.isUnreadable,
                  node.kind == .image,
                  node.allocatedSize >= minFileSize else {
                continue
            }

            let nodeID = NodeID(index)
            let path = tree.path(of: nodeID)
            if let dHash = imageHasher.computeDHash64(at: path) {
                hashedImages.append(
                    HashedImage(
                        nodeID: nodeID,
                        path: path,
                        size: node.allocatedSize,
                        hash: dHash
                    )
                )
            }

            if hashedImages.count.isMultiple(of: 32) {
                await Task.yield()
            }
        }

        guard hashedImages.count >= 2 else { return [] }

        // Connected-components (single-linkage) clustering via disjoint-set union.
        var parent = Array(0..<hashedImages.count)
        var rank = Array(repeating: 0, count: hashedImages.count)

        func findRoot(_ element: Int) -> Int {
            var x = element
            while parent[x] != x {
                parent[x] = parent[parent[x]]
                x = parent[x]
            }
            return x
        }

        func union(_ a: Int, _ b: Int) {
            let rootA = findRoot(a)
            let rootB = findRoot(b)
            guard rootA != rootB else { return }
            if rank[rootA] < rank[rootB] {
                parent[rootA] = rootB
            } else if rank[rootA] > rank[rootB] {
                parent[rootB] = rootA
            } else {
                parent[rootB] = rootA
                rank[rootA] += 1
            }
        }

        for i in 0..<(hashedImages.count - 1) {
            if Task.isCancelled { return [] }
            let hashA = hashedImages[i].hash
            for j in (i + 1)..<hashedImages.count {
                let distance = (hashA ^ hashedImages[j].hash).nonzeroBitCount
                if distance <= maxHammingDistance {
                    union(i, j)
                }
            }
        }

        var clustersByRoot: [Int: [HashedImage]] = [:]
        for i in 0..<hashedImages.count {
            clustersByRoot[findRoot(i), default: []].append(hashedImages[i])
        }

        var groups: [SimilarPhotoGroup] = []
        for members in clustersByRoot.values where members.count >= 2 {
            let sortedMembers = members.sorted { lhs, rhs in
                if lhs.size != rhs.size { return lhs.size > rhs.size }
                if lhs.path != rhs.path { return lhs.path < rhs.path }
                return lhs.nodeID < rhs.nodeID
            }

            let totalBytes = sortedMembers.reduce(UInt64(0)) { $0 &+ $1.size }
            let largestSize = sortedMembers.first?.size ?? 0
            let savings = totalBytes > largestSize ? totalBytes - largestSize : 0

            var observedMaxDistance = 0
            for a in 0..<(sortedMembers.count - 1) {
                for b in (a + 1)..<sortedMembers.count {
                    let dist = (sortedMembers[a].hash ^ sortedMembers[b].hash).nonzeroBitCount
                    if dist > observedMaxDistance {
                        observedMaxDistance = dist
                    }
                }
            }

            let groupID = "similar-\(sortedMembers[0].nodeID)-\(String(sortedMembers[0].hash, radix: 16))"
            groups.append(
                SimilarPhotoGroup(
                    id: groupID,
                    nodeIDs: sortedMembers.map(\.nodeID),
                    paths: sortedMembers.map(\.path),
                    totalBytes: totalBytes,
                    potentialSavingsBytes: savings,
                    maxHammingDistance: observedMaxDistance
                )
            )
        }

        groups.sort { lhs, rhs in
            if lhs.potentialSavingsBytes != rhs.potentialSavingsBytes {
                return lhs.potentialSavingsBytes > rhs.potentialSavingsBytes
            }
            if lhs.totalBytes != rhs.totalBytes {
                return lhs.totalBytes > rhs.totalBytes
            }
            return lhs.id < rhs.id
        }

        if groups.count > maxGroups {
            return Array(groups.prefix(maxGroups))
        }
        return groups
    }

    private static func streamSHA256Hex(
        path: String,
        fileSize: UInt64,
        chunkSize: Int,
        fileSystem: any FileSystemProvider
    ) -> String? {
        var hasher = PureSHA256()
        var offset: UInt64 = 0
        while offset < fileSize {
            if Task.isCancelled { return nil }
            let remaining = fileSize - offset
            let toRead = Int(min(UInt64(chunkSize), remaining))
            guard let chunk = try? fileSystem.readBytes(at: path, offset: offset, count: toRead) else {
                return nil
            }
            if chunk.isEmpty {
                break
            }
            hasher.update(chunk)
            offset &+= UInt64(chunk.count)
            if chunk.count < toRead {
                break
            }
        }
        return hasher.finalizeHex()
    }

    private static func directChildren(
        atPaths paths: [String],
        in tree: ScanTree,
        excludingNames: Set<String> = []
    ) -> [NodeID] {
        var collected: [NodeID] = []
        var seen: Set<NodeID> = []
        for path in paths {
            guard let dirID = tree.findNode(byPath: path) else { continue }
            for childID in tree.children(of: dirID) {
                if !excludingNames.isEmpty && excludingNames.contains(tree.name(of: childID)) {
                    continue
                }
                if seen.insert(childID).inserted {
                    collected.append(childID)
                }
            }
        }
        return collected
    }

    private static func matches(
        nodeID: NodeID,
        node: ScanNode,
        in tree: ScanTree,
        filter: ScanFilter,
        referenceDate: Date
    ) -> Bool {
        if !filter.includeHidden && node.isHidden {
            return false
        }
        if let minSize = filter.minSize, node.allocatedSize < minSize {
            return false
        }
        if let maxSize = filter.maxSize, node.allocatedSize > maxSize {
            return false
        }
        if let kinds = filter.kinds, !kinds.contains(node.kind) {
            return false
        }
        if let olderThanDays = filter.olderThanDays {
            let cutoff = ScanTree.clampedTimestamp(
                referenceDate.timeIntervalSince1970 - TimeInterval(max(0, olderThanDays)) * 86_400
            )
            guard node.modificationTime > 0 && node.modificationTime <= cutoff else {
                return false
            }
        }
        if let notOpenedForDays = filter.notOpenedForDays {
            let cutoff = ScanTree.clampedTimestamp(
                referenceDate.timeIntervalSince1970 - TimeInterval(max(0, notOpenedForDays)) * 86_400
            )
            let effectiveTime = node.lastAccessTime > 0 ? node.lastAccessTime : node.modificationTime
            guard effectiveTime > 0 && effectiveTime <= cutoff else {
                return false
            }
        }

        let query = filter.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            let target = query.contains("/") ? tree.path(of: nodeID) : tree.name(of: nodeID)
            if query.contains("*") || query.contains("?") {
                if !globMatchCaseInsensitive(pattern: query, text: target) {
                    return false
                }
            } else if target.range(of: query, options: .caseInsensitive) == nil {
                return false
            }
        }

        return true
    }

    private static func sortNodeIDs(
        _ nodeIDs: [NodeID],
        in tree: ScanTree,
        sortBy: SortColumn,
        ascending: Bool
    ) -> [NodeID] {
        nodeIDs.sorted { lhsID, rhsID in
            guard let lhs = tree.node(id: lhsID), let rhs = tree.node(id: rhsID) else {
                return lhsID < rhsID
            }

            let comparison: ComparisonResult
            switch sortBy {
            case .name:
                comparison = tree.name(of: lhsID).localizedCaseInsensitiveCompare(tree.name(of: rhsID))
            case .allocatedSize, .percentOfParent:
                comparison = compareValues(lhs.allocatedSize, rhs.allocatedSize)
            case .items:
                comparison = compareValues(lhs.itemCount, rhs.itemCount)
            case .modified:
                comparison = compareValues(lhs.modificationTime, rhs.modificationTime)
            case .lastOpened:
                comparison = compareValues(lhs.lastAccessTime, rhs.lastAccessTime)
            case .kind:
                let kindOrder = lhs.kind.displayName.localizedCaseInsensitiveCompare(rhs.kind.displayName)
                if kindOrder != .orderedSame {
                    comparison = kindOrder
                } else {
                    comparison = compareValues(lhs.allocatedSize, rhs.allocatedSize)
                }
            }

            if comparison == .orderedSame {
                return lhsID < rhsID
            }
            return ascending ? (comparison == .orderedAscending) : (comparison == .orderedDescending)
        }
    }

    private static func compareValues<T: Comparable>(_ lhs: T, _ rhs: T) -> ComparisonResult {
        if lhs < rhs { return .orderedAscending }
        if lhs > rhs { return .orderedDescending }
        return .orderedSame
    }

    private static func globMatchCaseInsensitive(pattern: String, text: String) -> Bool {
        let p = Array(pattern.lowercased())
        let t = Array(text.lowercased())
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

    private static func hexString(from digest: Data) -> String {
        let hexDigits: [UInt8] = Array("0123456789abcdef".utf8)
        var chars: [UInt8] = []
        chars.reserveCapacity(digest.count * 2)
        for byte in digest {
            chars.append(hexDigits[Int(byte >> 4)])
            chars.append(hexDigits[Int(byte & 0x0f)])
        }
        return String(decoding: chars, as: UTF8.self)
    }
}
