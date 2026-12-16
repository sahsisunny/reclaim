import Foundation
import Testing
@testable import PlatformAbstraction
@testable import ScannerCore

// MARK: - Mock FileSystemProvider

private final class MockScannerFS: FileSystemProvider, @unchecked Sendable {
    private let lock = NSLock()
    let homeDirectoryPath: String

    private var items: [String: FileEntryMetadata] = [:]
    private var listings: [String: DirectoryListing] = [:]
    private var errorsOnList: [String: Error] = [:]
    private var firmlinks: Set<String> = []
    private var fileContents: [String: Data] = [:]
    private var listDelayNanoseconds: UInt64 = 0
    private var readCalls: [(path: String, offset: UInt64, count: Int)] = []
    private var listCalls: [String] = []

    init(homeDirectoryPath: String = "/Users/tester") {
        self.homeDirectoryPath = homeDirectoryPath
    }

    func setRoot(_ meta: FileEntryMetadata) {
        lock.withLock {
            items[meta.path] = meta
        }
    }

    func setListing(_ path: String, entries: [FileEntryMetadata], unreadableReason: String? = nil) {
        lock.withLock {
            listings[path] = DirectoryListing(entries: entries, unreadableReason: unreadableReason)
            for entry in entries {
                items[entry.path] = entry
            }
        }
    }

    func setListError(_ path: String, error: Error) {
        lock.withLock {
            errorsOnList[path] = error
        }
    }

    func setFirmlinked(_ path: String) {
        _ = lock.withLock {
            firmlinks.insert(path)
        }
    }

    func setFileData(_ data: Data, at path: String) {
        lock.withLock {
            fileContents[path] = data
        }
    }

    func setListDelay(nanoseconds: UInt64) {
        lock.withLock {
            listDelayNanoseconds = nanoseconds
        }
    }

    func recordedReadCalls() -> [(path: String, offset: UInt64, count: Int)] {
        lock.withLock { readCalls }
    }

    func recordedListCalls() -> [String] {
        lock.withLock { listCalls }
    }

    func clearRecordedListCalls() {
        lock.withLock { listCalls.removeAll() }
    }

    func removeItem(at path: String) {
        lock.withLock {
            items.removeValue(forKey: path)
            listings.removeValue(forKey: path)
            errorsOnList.removeValue(forKey: path)
            let prefix = path == "/" ? "/" : path + "/"
            for key in items.keys where key.hasPrefix(prefix) {
                items.removeValue(forKey: key)
            }
            for key in listings.keys where key.hasPrefix(prefix) {
                listings.removeValue(forKey: key)
            }
            for key in errorsOnList.keys where key.hasPrefix(prefix) {
                errorsOnList.removeValue(forKey: key)
            }
        }
    }

    func listDirectory(at path: String) throws -> DirectoryListing {
        let delay = lock.withLock { listDelayNanoseconds }
        if delay > 0 {
            Thread.sleep(forTimeInterval: Double(delay) / 1_000_000_000.0)
        }
        return try lock.withLock {
            listCalls.append(path)
            if let error = errorsOnList[path] {
                throw error
            }
            guard let listing = listings[path] else {
                throw PlatformError.itemNotFound(path: path)
            }
            return listing
        }
    }

    func statItem(at path: String) throws -> FileEntryMetadata {
        try lock.withLock {
            guard let meta = items[path] else {
                throw PlatformError.itemNotFound(path: path)
            }
            return meta
        }
    }

    func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool {
        lock.withLock {
            rootPath == "/" && firmlinks.contains(path)
        }
    }

    func isFileInUse(at path: String) -> Bool { false }
    func ownerAppName(for path: String) -> String? { nil }
    func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool { false }

    func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data {
        lock.withLock {
            readCalls.append((path: path, offset: offset, count: count))
            guard let data = fileContents[path] else {
                return Data()
            }
            let start = Int(min(offset, UInt64(data.count)))
            let end = min(data.count, start + max(0, count))
            return Data(data[start..<end])
        }
    }

    func moveItem(from sourcePath: String, to destinationPath: String) throws {}
    func compressItem(at sourcePath: String, to archivePath: String) throws {}

    func exists(at path: String) -> Bool {
        lock.withLock { items[path] != nil }
    }
}

// MARK: - Helper Tree Builder

private func makeNode(
    name: String,
    path: String,
    allocatedSize: UInt64 = 0,
    logicalSize: UInt64? = nil,
    deviceID: UInt64 = 1,
    inode: UInt64 = 0,
    linkCount: UInt32 = 1,
    isDirectory: Bool = false,
    isSymlink: Bool = false,
    isPackage: Bool = false,
    isHidden: Bool = false,
    isCloudPlaceholder: Bool = false,
    modificationDate: TimeInterval = 1_760_000_000,
    lastAccessDate: TimeInterval = 1_760_000_000,
    kind: FileKind? = nil
) -> FileEntryMetadata {
    FileEntryMetadata(
        name: name,
        path: path,
        allocatedSize: allocatedSize,
        logicalSize: logicalSize ?? allocatedSize,
        deviceID: deviceID,
        inode: inode,
        linkCount: linkCount,
        isDirectory: isDirectory,
        isSymlink: isSymlink,
        isPackage: isPackage,
        isHidden: isHidden,
        isCloudPlaceholder: isCloudPlaceholder,
        modificationDate: modificationDate,
        lastAccessDate: lastAccessDate,
        fileKindHint: kind
    )
}

// MARK: - Suite

@Suite("ScannerCore Tests")
struct ScannerCoreTests {

    // MARK: 1. ScanNode Memory Layout

    @Test("ScanNode memory layout is compact (stride <= 64 bytes)")
    func scanNodeMemoryLayout() {
        #expect(MemoryLayout<ScanNode>.stride <= 64)
        #expect(MemoryLayout<ScanNode>.size <= 64)
        #expect(MemoryLayout<ScanNode>.stride < 100)
    }

    // MARK: 2. StringPool & ScanTree

    @Test("StringPool interning, deduplication, compactLookup, and Codable round-trip")
    func stringPoolBehavior() throws {
        var pool = StringPool()
        #expect(pool.count == 1)
        #expect(pool.string(for: 0) == "")
        #expect(pool.string(for: 999) == "")

        let idA1 = pool.intern("Documents")
        let idB = pool.intern("Downloads")
        let idA2 = pool.intern("Documents")

        #expect(idA1 == idA2)
        #expect(idA1 != idB)
        #expect(pool.count == 3)
        #expect(pool.string(for: idA1) == "Documents")
        #expect(pool.string(for: idB) == "Downloads")

        pool.compactLookup()
        #expect(pool.string(for: idA1) == "Documents")
        #expect(pool.string(for: idB) == "Downloads")

        let data = try JSONEncoder().encode(pool)
        let decoded = try JSONDecoder().decode(StringPool.self, from: data)
        #expect(decoded == pool)
        #expect(decoded.string(for: idB) == "Downloads")
    }

    @Test("ScanTree path reconstruction, findNode, normalizePath, and clampedTimestamp")
    func scanTreePathReconstruction() {
        var pool = StringPool()
        let rootName = pool.intern("/")
        let usersName = pool.intern("Users")
        let aliceName = pool.intern("alice")
        let fileName = pool.intern("notes.txt")

        let nodes = [
            ScanNode(nameID: rootName, parent: invalidNodeID, firstChild: 1, nextSibling: invalidNodeID, flags: [.isDirectory], kind: .folder, depth: 0),
            ScanNode(nameID: usersName, parent: 0, firstChild: 2, nextSibling: invalidNodeID, flags: [.isDirectory], kind: .folder, depth: 1),
            ScanNode(nameID: aliceName, parent: 1, firstChild: 3, nextSibling: invalidNodeID, flags: [.isDirectory], kind: .folder, depth: 2),
            ScanNode(nameID: fileName, parent: 2, firstChild: invalidNodeID, nextSibling: invalidNodeID, allocatedSize: 4096, logicalSize: 120, itemCount: 1, flags: [], kind: .document, depth: 3)
        ]

        let rootTree = ScanTree(rootID: 0, rootPath: "/", nodes: nodes, stringPool: pool)
        #expect(rootTree.path(of: 0) == "/")
        #expect(rootTree.path(of: 1) == "/Users")
        #expect(rootTree.path(of: 2) == "/Users/alice")
        #expect(rootTree.path(of: 3) == "/Users/alice/notes.txt")
        #expect(rootTree.findNode(byPath: "/") == 0)
        #expect(rootTree.findNode(byPath: "/Users/alice/notes.txt/") == 3)
        #expect(rootTree.findNode(byPath: "/Users/bob") == nil)

        let subTree = ScanTree(rootID: 0, rootPath: "/Users/alice///", nodes: [
            ScanNode(nameID: aliceName, parent: invalidNodeID, firstChild: 1, nextSibling: invalidNodeID, flags: [.isDirectory], kind: .folder, depth: 0),
            ScanNode(nameID: fileName, parent: 0, firstChild: invalidNodeID, nextSibling: invalidNodeID, allocatedSize: 4096, flags: [], kind: .document, depth: 1)
        ], stringPool: pool)
        #expect(subTree.rootPath == "/Users/alice")
        #expect(subTree.path(of: 0) == "/Users/alice")
        #expect(subTree.path(of: 1) == "/Users/alice/notes.txt")
        #expect(subTree.findNode(byPath: "/Users/alice/notes.txt") == 1)

        #expect(ScanTree.normalizePath("") == "/")
        #expect(ScanTree.normalizePath("/") == "/")
        #expect(ScanTree.normalizePath("/a/b///") == "/a/b")
        #expect(ScanTree.clampedTimestamp(-10) == 0)
        #expect(ScanTree.clampedTimestamp(.nan) == 0)
        #expect(ScanTree.clampedTimestamp(Double(Int32.max) + 5000) == Int32.max)
    }

    // MARK: 3. DiskScanner Behavior

    @Test("DiskScanner deduplicates hard links on same device and keeps different devices separate")
    func hardLinkDeduplication() async throws {
        let fs = MockScannerFS()
        fs.setRoot(makeNode(name: "root", path: "/root", isDirectory: true))
        fs.setListing("/root", entries: [
            makeNode(name: "linkA.bin", path: "/root/linkA.bin", allocatedSize: 8192, logicalSize: 5000, deviceID: 1, inode: 101, linkCount: 2),
            makeNode(name: "linkB.bin", path: "/root/linkB.bin", allocatedSize: 8192, logicalSize: 5000, deviceID: 1, inode: 101, linkCount: 2),
            makeNode(name: "otherDev.bin", path: "/root/otherDev.bin", allocatedSize: 4096, logicalSize: 2000, deviceID: 2, inode: 101, linkCount: 2)
        ])

        let scanner = DiskScanner(fileSystem: fs)
        let tree = try await scanner.scan(configuration: ScanConfiguration(rootPath: "/root", skipOtherMounts: false))

        #expect(tree.totalAllocatedSize == 8192 + 4096)
        #expect(tree.totalLogicalSize == 5000 + 2000)

        let idA = try #require(tree.findNode(byPath: "/root/linkA.bin"))
        let idB = try #require(tree.findNode(byPath: "/root/linkB.bin"))
        let allocA = tree.node(id: idA)?.allocatedSize ?? 0
        let allocB = tree.node(id: idB)?.allocatedSize ?? 0
        #expect(allocA + allocB == 8192)
        #expect((allocA == 8192 && allocB == 0) || (allocA == 0 && allocB == 8192))
    }

    @Test("DiskScanner does not traverse symlinks, skips firmlinks, and zeros cloud placeholder allocated bytes")
    func symlinksFirmlinksAndCloudPlaceholders() async throws {
        let fs = MockScannerFS()
        fs.setRoot(makeNode(name: "/", path: "/", deviceID: 1, isDirectory: true))
        fs.setFirmlinked("/System/Volumes/Data")

        fs.setListing("/", entries: [
            makeNode(name: "System", path: "/System", deviceID: 1, isDirectory: true),
            makeNode(name: "Users", path: "/Users", deviceID: 1, isDirectory: true),
            makeNode(name: "symlinkDir", path: "/symlinkDir", allocatedSize: 4096, logicalSize: 24, deviceID: 1, isDirectory: true, isSymlink: true)
        ])
        fs.setListing("/System", entries: [
            makeNode(name: "Volumes", path: "/System/Volumes", deviceID: 1, isDirectory: true)
        ])
        fs.setListing("/System/Volumes", entries: [
            makeNode(name: "Data", path: "/System/Volumes/Data", deviceID: 1, isDirectory: true)
        ])
        // Should never be queried because /System/Volumes/Data is firmlinked
        fs.setListing("/System/Volumes/Data", entries: [
            makeNode(name: "dup.bin", path: "/System/Volumes/Data/dup.bin", allocatedSize: 999_999, deviceID: 1)
        ])
        // Should never be queried because symlinkDir is a symlink
        fs.setListing("/symlinkDir", entries: [
            makeNode(name: "target.bin", path: "/symlinkDir/target.bin", allocatedSize: 888_888, deviceID: 1)
        ])
        fs.setListing("/Users", entries: [
            makeNode(name: "icloud.mov", path: "/Users/icloud.mov", allocatedSize: 500_000, logicalSize: 500_000, deviceID: 1, isCloudPlaceholder: true),
            makeNode(name: "local.txt", path: "/Users/local.txt", allocatedSize: 4096, logicalSize: 100, deviceID: 1)
        ])

        let scanner = DiskScanner(fileSystem: fs)
        let tree = try await scanner.scan(configuration: ScanConfiguration(rootPath: "/"))

        #expect(tree.findNode(byPath: "/System/Volumes/Data") == nil)
        #expect(tree.findNode(byPath: "/symlinkDir/target.bin") == nil)

        let symlinkID = try #require(tree.findNode(byPath: "/symlinkDir"))
        #expect(tree.node(id: symlinkID)?.isSymlink == true)
        #expect(tree.node(id: symlinkID)?.allocatedSize == 0)

        let cloudID = try #require(tree.findNode(byPath: "/Users/icloud.mov"))
        #expect(tree.node(id: cloudID)?.isCloudPlaceholder == true)
        #expect(tree.node(id: cloudID)?.allocatedSize == 0)
        #expect(tree.node(id: cloudID)?.logicalSize == 500_000)

        #expect(tree.totalAllocatedSize == 4096)
    }

    @Test("DiskScanner applies prefix and glob exclusion patterns and records unreadable areas")
    func exclusionsAndUnreadableAreas() async throws {
        let fs = MockScannerFS()
        fs.setRoot(makeNode(name: "root", path: "/root", isDirectory: true))
        fs.setListing("/root", entries: [
            makeNode(name: "keep", path: "/root/keep", isDirectory: true),
            makeNode(name: "excludedDir", path: "/root/excludedDir", isDirectory: true),
            makeNode(name: "secret", path: "/root/secret", isDirectory: true),
            makeNode(name: "denied", path: "/root/denied", isDirectory: true),
            makeNode(name: "scratch.tmp", path: "/root/scratch.tmp", allocatedSize: 4096),
            makeNode(name: "cache-1", path: "/root/cache-1", allocatedSize: 4096),
            makeNode(name: "cache-10", path: "/root/cache-10", allocatedSize: 8192)
        ])
        fs.setListing("/root/keep", entries: [
            makeNode(name: "build", path: "/root/keep/build", isDirectory: true),
            makeNode(name: "src.swift", path: "/root/keep/src.swift", allocatedSize: 2048)
        ])
        fs.setListing("/root/keep/build", entries: [
            makeNode(name: "out.o", path: "/root/keep/build/out.o", allocatedSize: 65_536)
        ])
        fs.setListing("/root/excludedDir", entries: [
            makeNode(name: "big.bin", path: "/root/excludedDir/big.bin", allocatedSize: 1_000_000)
        ])
        fs.setListing("/root/secret", entries: [], unreadableReason: "Permission denied")
        fs.setListError("/root/denied", error: PlatformError.permissionDenied(path: "/root/denied"))

        let config = ScanConfiguration(
            rootPath: "/root",
            exclusions: [
                "/root/excludedDir",
                "*.tmp",
                "cache-?",
                "/root/*/build"
            ]
        )
        let tree = try await DiskScanner(fileSystem: fs).scan(configuration: config)

        #expect(tree.findNode(byPath: "/root/excludedDir") == nil)
        #expect(tree.findNode(byPath: "/root/scratch.tmp") == nil)
        #expect(tree.findNode(byPath: "/root/cache-1") == nil)
        #expect(tree.findNode(byPath: "/root/keep/build") == nil)
        #expect(tree.findNode(byPath: "/root/cache-10") != nil)
        #expect(tree.findNode(byPath: "/root/keep/src.swift") != nil)
        #expect(tree.totalAllocatedSize == 8192 + 2048)

        #expect(tree.unreadableAreas.count == 2)
        let unreadablePaths = Set(tree.unreadableAreas.map(\.path))
        #expect(unreadablePaths == ["/root/secret", "/root/denied"])
        let secretID = try #require(tree.findNode(byPath: "/root/secret"))
        #expect(tree.node(id: secretID)?.isUnreadable == true)
    }

    @Test("DiskScanner supports pause/resume and cancels within 200ms")
    func pauseResumeAndCancellationLatency() async throws {
        let fs = MockScannerFS()
        fs.setRoot(makeNode(name: "root", path: "/root", isDirectory: true))
        var topEntries: [FileEntryMetadata] = []
        for i in 0..<40 {
            let dirPath = "/root/d\(i)"
            topEntries.append(makeNode(name: "d\(i)", path: dirPath, isDirectory: true))
            fs.setListing(dirPath, entries: [
                makeNode(name: "f.bin", path: "\(dirPath)/f.bin", allocatedSize: 1024)
            ])
        }
        fs.setListing("/root", entries: topEntries)
        fs.setListDelay(nanoseconds: 5_000_000) // 5ms per directory listing

        let scanner = DiskScanner(fileSystem: fs)

        // 1. Pause & Resume
        let pauseControl = ScanControl()
        let pauseTask = Task {
            try await scanner.scan(
                configuration: ScanConfiguration(rootPath: "/root", maxConcurrency: 2),
                control: pauseControl
            )
        }
        try await Task.sleep(for: .milliseconds(25))
        pauseControl.pause()
        #expect(pauseControl.isPaused)
        try await Task.sleep(for: .milliseconds(60))
        pauseControl.resume()
        #expect(!pauseControl.isPaused)
        let resumedTree = try await pauseTask.value
        #expect(resumedTree.totalAllocatedSize == 40 * 1024)

        // 2. Cancellation latency (< 200ms)
        let cancelControl = ScanControl()
        let cancelTask = Task<ScanTree, Error> {
            try await scanner.scan(
                configuration: ScanConfiguration(rootPath: "/root", maxConcurrency: 2),
                control: cancelControl
            )
        }
        try await Task.sleep(for: .milliseconds(20))
        let cancelStart = ContinuousClock.now
        cancelControl.cancel()
        do {
            _ = try await cancelTask.value
            Issue.record("Expected scan to throw CancellationError")
        } catch is CancellationError {
            // Expected
        }
        let elapsed = ContinuousClock.now - cancelStart
        let elapsedSeconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        #expect(elapsedSeconds < 0.2)
    }

    @Test("DiskScanner scanStream emits progressive events, completion, cancellation, and failure")
    func scanStreamEvents() async throws {
        let fs = MockScannerFS()
        fs.setRoot(makeNode(name: "root", path: "/root", isDirectory: true))
        var dirs: [FileEntryMetadata] = []
        for i in 0..<25 {
            let p = "/root/sub\(i)"
            dirs.append(makeNode(name: "sub\(i)", path: p, isDirectory: true))
            fs.setListing(p, entries: [makeNode(name: "data.bin", path: "\(p)/data.bin", allocatedSize: 4096)])
        }
        fs.setListing("/root", entries: dirs)
        fs.setListDelay(nanoseconds: 12_000_000)

        let scanner = DiskScanner(fileSystem: fs)
        var sawProgress = false
        var completedTree: ScanTree?
        for await event in scanner.scanStream(configuration: ScanConfiguration(rootPath: "/root", maxConcurrency: 2)) {
            switch event {
            case .progress(let progress):
                sawProgress = true
                #expect(progress.partialTree != nil)
            case .completed(let tree):
                completedTree = tree
            case .cancelled:
                Issue.record("Unexpected cancellation")
            case .failed(let msg):
                Issue.record("Unexpected failure: \(msg)")
            }
        }
        #expect(sawProgress)
        #expect(completedTree?.totalAllocatedSize == 25 * 4096)

        // Stream cancellation emits .cancelled
        let cancelControl = ScanControl()
        let stream = scanner.scanStream(
            configuration: ScanConfiguration(rootPath: "/root", maxConcurrency: 1),
            control: cancelControl
        )
        var sawCancelled = false
        for await event in stream {
            if case .progress = event {
                cancelControl.cancel()
            } else if case .cancelled = event {
                sawCancelled = true
            }
        }
        #expect(sawCancelled)

        // Missing root emits .failed
        var sawFailed = false
        for await event in scanner.scanStream(configuration: ScanConfiguration(rootPath: "/nonexistent")) {
            if case .failed = event {
                sawFailed = true
            }
        }
        #expect(sawFailed)

        // emitPartialTrees = false suppresses intermediate tree copies while preserving counters and final tree
        var counterOnlyProgressCount = 0
        var finalLowMemTree: ScanTree?
        for await event in scanner.scanStream(
            configuration: ScanConfiguration(
                rootPath: "/root",
                maxConcurrency: 2,
                qos: .background,
                emitPartialTrees: false
            )
        ) {
            switch event {
            case .progress(let progress):
                counterOnlyProgressCount += 1
                #expect(progress.partialTree == nil)
            case .completed(let tree):
                finalLowMemTree = tree
            default:
                break
            }
        }
        #expect(counterOnlyProgressCount > 0)
        #expect(finalLowMemTree?.totalAllocatedSize == 25 * 4096)
    }

    // MARK: 4. SquarifiedTreemapLayout

    @Test("SquarifiedTreemapLayout conserves area proportionally and respects maxItems")
    func treemapLayoutAreaConservationAndMaxItems() {
        var pool = StringPool()
        let rootID = pool.intern("root")
        let names = ["a", "b", "c", "d", "e", "f"].map { pool.intern($0) }
        let sizes: [UInt64] = [6000, 3000, 2000, 1000, 500, 500] // sum = 13000

        var nodes: [ScanNode] = [
            ScanNode(
                nameID: rootID,
                parent: invalidNodeID,
                firstChild: 1,
                nextSibling: invalidNodeID,
                allocatedSize: sizes.reduce(0, +),
                flags: [.isDirectory],
                kind: .folder,
                depth: 0
            )
        ]
        for i in 0..<names.count {
            nodes.append(
                ScanNode(
                    nameID: names[i],
                    parent: 0,
                    firstChild: invalidNodeID,
                    nextSibling: i + 1 < names.count ? NodeID(i + 2) : invalidNodeID,
                    allocatedSize: sizes[i],
                    itemCount: 1,
                    flags: [],
                    kind: .document,
                    depth: 1
                )
            )
        }
        let tree = ScanTree(rootID: 0, rootPath: "/root", nodes: nodes, stringPool: pool)

        let width = 1000.0
        let height = 650.0
        let totalCanvasArea = width * height
        let rects = SquarifiedTreemapLayout.compute(
            tree: tree,
            rootID: 0,
            width: width,
            height: height,
            maxDepth: 1,
            maxItems: 50
        )

        #expect(rects.count == 6)
        let totalSize = Double(sizes.reduce(0, +))
        var areaSum = 0.0
        for rect in rects {
            #expect(rect.width > 0)
            #expect(rect.height > 0)
            #expect(rect.x >= -1e-6 && rect.x + rect.width <= width + 1e-6)
            #expect(rect.y >= -1e-6 && rect.y + rect.height <= height + 1e-6)

            let rectArea = rect.width * rect.height
            areaSum += rectArea
            let expectedArea = (Double(rect.allocatedSize) / totalSize) * totalCanvasArea
            #expect(abs(rectArea - expectedArea) < 1e-4)

            let aspect = max(rect.width / rect.height, rect.height / rect.width)
            #expect(aspect < 5.0)
        }
        #expect(abs(areaSum - totalCanvasArea) < 1e-4)

        let capped = SquarifiedTreemapLayout.compute(
            tree: tree,
            rootID: 0,
            width: width,
            height: height,
            maxDepth: 2,
            maxItems: 3
        )
        #expect(capped.count == 3)
    }

    // MARK: 5. SunburstLayout

    @Test("SunburstLayout conserves 2*pi angle, aggregates small slices, and hitTests accurately")
    func sunburstLayoutAnglesAggregationAndHitTest() throws {
        var pool = StringPool()
        let rootName = pool.intern("root")
        let bigName = pool.intern("bigDir")
        let bigSubName = pool.intern("inner.bin")
        let medName = pool.intern("medium.zip")
        let small1Name = pool.intern("tiny1.txt")
        let small2Name = pool.intern("tiny2.txt")

        // Total = 1000: bigDir=700, medium=296, tiny1=2, tiny2=2
        // Span for tiny1 and tiny2: 2 * pi * 0.002 ~= 0.0125 rad < 0.05 -> aggregated into "2 smaller items"
        let nodes = [
            ScanNode(nameID: rootName, parent: invalidNodeID, firstChild: 1, nextSibling: invalidNodeID, allocatedSize: 1000, flags: [.isDirectory], kind: .folder, depth: 0),
            ScanNode(nameID: bigName, parent: 0, firstChild: 4, nextSibling: 2, allocatedSize: 700, flags: [.isDirectory], kind: .folder, depth: 1),
            ScanNode(nameID: medName, parent: 0, firstChild: invalidNodeID, nextSibling: 3, allocatedSize: 296, itemCount: 1, flags: [], kind: .archive, depth: 1),
            ScanNode(nameID: small1Name, parent: 0, firstChild: invalidNodeID, nextSibling: 5, allocatedSize: 2, itemCount: 1, flags: [], kind: .document, depth: 1),
            ScanNode(nameID: bigSubName, parent: 1, firstChild: invalidNodeID, nextSibling: invalidNodeID, allocatedSize: 700, itemCount: 1, flags: [], kind: .other, depth: 2),
            ScanNode(nameID: small2Name, parent: 0, firstChild: invalidNodeID, nextSibling: invalidNodeID, allocatedSize: 2, itemCount: 1, flags: [], kind: .document, depth: 1)
        ]

        let tree = ScanTree(rootID: 0, rootPath: "/root", nodes: nodes, stringPool: pool)
        let slices = SunburstLayout.compute(tree: tree, rootID: 0, maxDepth: 2, minAngleRadians: 0.05)

        let depth1 = slices.filter { $0.depth == 1 }
        let angleSum = depth1.reduce(0.0) { $0 + ($1.endAngle - $1.startAngle) }
        #expect(abs(angleSum - 2.0 * Double.pi) < 1e-6)

        let agg = try #require(depth1.first { $0.isAggregate })
        #expect(agg.label == "2 smaller items")
        #expect(agg.aggregateCount == 2)
        #expect(agg.nodeID == nil)
        #expect(agg.allocatedSize == 4)

        // Hit-testing: center hole (< 0.2) returns nil
        #expect(SunburstLayout.hitTest(slices: slices, angle: 0.5, radius: 0.1) == nil)
        // Outside (> 1.0) returns nil
        #expect(SunburstLayout.hitTest(slices: slices, angle: 0.5, radius: 1.05) == nil)

        // Ring 1 is [0.2, 0.6], Ring 2 is [0.6, 1.0]
        let hitBig = SunburstLayout.hitTest(slices: slices, angle: 0.5, radius: 0.4)
        #expect(hitBig?.label == "bigDir")

        let hitInner = SunburstLayout.hitTest(slices: slices, angle: 0.5, radius: 0.8)
        #expect(hitInner?.label == "inner.bin")

        // Negative angle wrap-around into aggregate wedge near 2*pi
        let hitAgg = SunburstLayout.hitTest(slices: slices, angle: -0.005, radius: 0.4)
        #expect(hitAgg?.isAggregate == true)
    }

    // MARK: 6. PureSHA256

    @Test("PureSHA256 matches FIPS 180-4 test vectors and incremental streaming")
    func pureSHA256Vectors() {
        #expect(
            PureSHA256.hexDigest(Data()) ==
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        #expect(
            PureSHA256.hexDigest(Data("abc".utf8)) ==
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        #expect(
            PureSHA256.hexDigest(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)) ==
            "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
        )

        var streaming = PureSHA256()
        streaming.update(Data("a".utf8))
        streaming.update(Data("b".utf8))
        streaming.update(Data("c".utf8))
        #expect(streaming.finalizeHex() == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    // MARK: 7. ScanQueryEngine

    @Test("ScanQueryEngine sorts across all SortColumns and filters by size, kind, age, and hidden")
    func queryEngineSortAndFilter() {
        let now: TimeInterval = 1_760_000_000
        let oldMod = now - 60 * 86_400
        let olderAccess = now - 90 * 86_400

        var pool = StringPool()
        let rootName = pool.intern("root")
        let alphaName = pool.intern("alpha.jpg")
        let betaName = pool.intern("beta.mp4")
        let hiddenName = pool.intern(".secret.log")

        let nodes = [
            ScanNode(nameID: rootName, parent: invalidNodeID, firstChild: 1, nextSibling: invalidNodeID, allocatedSize: 3500, itemCount: 3, flags: [.isDirectory], kind: .folder, depth: 0),
            ScanNode(nameID: betaName, parent: 0, firstChild: invalidNodeID, nextSibling: 2, allocatedSize: 2000, itemCount: 5, modificationTime: Int32(now - 2 * 86_400), lastAccessTime: Int32(now - 1 * 86_400), flags: [], kind: .video, depth: 1),
            ScanNode(nameID: alphaName, parent: 0, firstChild: invalidNodeID, nextSibling: 3, allocatedSize: 1000, itemCount: 1, modificationTime: Int32(oldMod), lastAccessTime: Int32(olderAccess), flags: [], kind: .image, depth: 1),
            ScanNode(nameID: hiddenName, parent: 0, firstChild: invalidNodeID, nextSibling: invalidNodeID, allocatedSize: 500, itemCount: 2, modificationTime: Int32(now - 40 * 86_400), lastAccessTime: Int32(now - 40 * 86_400), flags: [.isHidden], kind: .log, depth: 1)
        ]

        let tree = ScanTree(rootID: 0, rootPath: "/root", nodes: nodes, stringPool: pool, scannedAt: Date(timeIntervalSince1970: now))

        #expect(ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .name, ascending: true) == [3, 2, 1])
        #expect(ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .allocatedSize, ascending: false) == [1, 2, 3])
        #expect(ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .percentOfParent, ascending: true) == [3, 2, 1])
        #expect(ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .items, ascending: false) == [1, 3, 2])
        #expect(ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .modified, ascending: true) == [2, 3, 1])
        #expect(ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .lastOpened, ascending: false) == [1, 3, 2])

        let byKindAsc = ScanQueryEngine.sortedChildren(of: 0, in: tree, sortBy: .kind, ascending: true)
        #expect(byKindAsc == [2, 3, 1]) // Image < Log < Video

        let nonHiddenMinSize = ScanQueryEngine.sortedChildren(
            of: 0,
            in: tree,
            sortBy: .name,
            ascending: true,
            filter: ScanFilter(minSize: 800, maxSize: 2500, kinds: [.image, .video], includeHidden: false)
        )
        #expect(nonHiddenMinSize == [2, 1])

        let oldOnly = ScanQueryEngine.sortedChildren(
            of: 0,
            in: tree,
            sortBy: .name,
            ascending: true,
            filter: ScanFilter(olderThanDays: 50, notOpenedForDays: 80)
        )
        #expect(oldOnly == [2])

        let globHits = ScanQueryEngine.search(in: tree, under: 0, filter: ScanFilter(searchText: "*.mp4"))
        #expect(globHits == [1])
    }

    @Test("ScanQueryEngine computes smart categories cleanly")
    func smartCategoriesComputation() async throws {
        let now = Date().timeIntervalSince1970
        let oldTime = now - 250 * 86_400
        let home = "/Users/tester"

        let fs = MockScannerFS(homeDirectoryPath: home)
        fs.setRoot(makeNode(name: "tester", path: home, isDirectory: true, modificationDate: now, lastAccessDate: now))
        fs.setListing(home, entries: [
            makeNode(name: "Downloads", path: "\(home)/Downloads", isDirectory: true, modificationDate: now, lastAccessDate: now),
            makeNode(name: ".Trash", path: "\(home)/.Trash", isDirectory: true, isHidden: true, modificationDate: now, lastAccessDate: now),
            makeNode(name: "Library", path: "\(home)/Library", isDirectory: true, modificationDate: now, lastAccessDate: now),
            makeNode(name: "Project", path: "\(home)/Project", isDirectory: true, modificationDate: now, lastAccessDate: now),
            makeNode(name: "huge.iso", path: "\(home)/huge.iso", allocatedSize: 600_000_000, modificationDate: oldTime, lastAccessDate: oldTime)
        ])
        fs.setListing("\(home)/Downloads", entries: [
            makeNode(name: "installer.dmg", path: "\(home)/Downloads/installer.dmg", allocatedSize: 100_000, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/.Trash", entries: [
            makeNode(name: "old.zip", path: "\(home)/.Trash/old.zip", allocatedSize: 200_000, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Library", entries: [
            makeNode(name: "Caches", path: "\(home)/Library/Caches", isDirectory: true, modificationDate: now, lastAccessDate: now),
            makeNode(name: "Developer", path: "\(home)/Library/Developer", isDirectory: true, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Library/Caches", entries: [
            makeNode(name: "com.example.app", path: "\(home)/Library/Caches/com.example.app", allocatedSize: 50_000, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Library/Developer", entries: [
            makeNode(name: "Xcode", path: "\(home)/Library/Developer/Xcode", isDirectory: true, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Library/Developer/Xcode", entries: [
            makeNode(name: "DerivedData", path: "\(home)/Library/Developer/Xcode/DerivedData", isDirectory: true, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Library/Developer/Xcode/DerivedData", entries: [
            makeNode(name: "App-abc", path: "\(home)/Library/Developer/Xcode/DerivedData/App-abc", allocatedSize: 300_000, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Project", entries: [
            makeNode(name: "node_modules", path: "\(home)/Project/node_modules", isDirectory: true, modificationDate: now, lastAccessDate: now)
        ])
        fs.setListing("\(home)/Project/node_modules", entries: [
            makeNode(name: "pkg.js", path: "\(home)/Project/node_modules/pkg.js", allocatedSize: 25_000, modificationDate: now, lastAccessDate: now)
        ])

        let tree = try await DiskScanner(fileSystem: fs).scan(configuration: ScanConfiguration(rootPath: home))
        let categories = ScanQueryEngine.computeSmartCategories(
            tree: tree,
            homePath: home,
            largeThresholdBytes: 500_000_000,
            oldThresholdDays: 180
        )

        let byKind = Dictionary(uniqueKeysWithValues: categories.map { ($0.category, $0) })
        #expect(byKind[.largeFiles]?.totalBytes == 600_000_000)
        #expect(byKind[.oldAndUnused]?.itemCount == 1)
        #expect(byKind[.downloads]?.totalBytes == 100_000)
        #expect(byKind[.trash]?.totalBytes == 200_000)
        #expect(byKind[.cachesAndLogs]?.totalBytes == 50_000)
        #expect(byKind[.developerData]?.totalBytes == 325_000)
    }

    @Test("ScanQueryEngine 3-stage findDuplicates filters by size, 4KB header, and full hash")
    func threeStageDuplicateDetection() async throws {
        let fs = MockScannerFS()
        let root = "/dups"
        fs.setRoot(makeNode(name: "dups", path: root, isDirectory: true))

        // True large duplicate pair (10 KB)
        let dupLargeData = Data(repeating: 0xAA, count: 10_000)
        // Same size (10 KB) & same first 4 KB, different tail (caught at stage 3)
        let nearDupData1 = Data(repeating: 0xBB, count: 10_000)
        var nearDupData2 = nearDupData1
        nearDupData2[6000] = 0xCC
        // Same size (10 KB), different first 4 KB (caught at stage 2 — no full hash read!)
        let headerDiff1 = Data(repeating: 0xDD, count: 10_000)
        var headerDiff2 = headerDiff1
        headerDiff2[10] = 0xEE
        // Small duplicate pair (2 KB <= 4 KB)
        let dupSmallData = Data(repeating: 0x55, count: 2048)
        // Unique size (caught at stage 1)
        let uniqueData = Data(repeating: 0x11, count: 7777)

        let entries: [(String, Data)] = [
            ("dup1.bin", dupLargeData),
            ("dup2.bin", dupLargeData),
            ("near1.bin", nearDupData1),
            ("near2.bin", nearDupData2),
            ("hdiff1.bin", headerDiff1),
            ("hdiff2.bin", headerDiff2),
            ("small1.bin", dupSmallData),
            ("small2.bin", dupSmallData),
            ("unique.bin", uniqueData)
        ]

        var metaEntries: [FileEntryMetadata] = []
        for (idx, item) in entries.enumerated() {
            let path = "\(root)/\(item.0)"
            fs.setFileData(item.1, at: path)
            metaEntries.append(makeNode(
                name: item.0,
                path: path,
                allocatedSize: UInt64(item.1.count),
                logicalSize: UInt64(item.1.count),
                inode: UInt64(idx + 1)
            ))
        }
        fs.setListing(root, entries: metaEntries)

        let tree = try await DiskScanner(fileSystem: fs).scan(configuration: ScanConfiguration(rootPath: root))
        let groups = await ScanQueryEngine.findDuplicates(in: tree, fileSystem: fs, minFileSize: 100)

        #expect(groups.count == 2)
        #expect(groups[0].fileSize == 10_000)
        #expect(groups[0].wastedBytes == 10_000)
        #expect(Set(groups[0].paths) == ["\(root)/dup1.bin", "\(root)/dup2.bin"])
        #expect(groups[0].sha256 == PureSHA256.hexDigest(dupLargeData))

        #expect(groups[1].fileSize == 2048)
        #expect(groups[1].wastedBytes == 2048)
        #expect(Set(groups[1].paths) == ["\(root)/small1.bin", "\(root)/small2.bin"])

        // Verify stage 1 (unique.bin) was never read, and stage 2 (hdiff*) never reached stage 3 (offset > 0)
        let reads = fs.recordedReadCalls()
        #expect(!reads.contains { $0.path == "\(root)/unique.bin" })
        #expect(!reads.contains { $0.path == "\(root)/hdiff1.bin" && $0.offset > 0 })
        #expect(!reads.contains { $0.path == "\(root)/hdiff2.bin" && $0.offset > 0 })
    }

    // MARK: 8. Incremental Rescan (SC-8)

    @Test("DiskScanner.incrementalRescan handles added/modified files, deleted dirs, overlapping paths, and preserves untouched subtrees")
    func incrementalRescanBehavior() async throws {
        let fs = MockScannerFS()
        let root = "/root"
        fs.setRoot(makeNode(name: "root", path: root, isDirectory: true))
        fs.setListing(root, entries: [
            makeNode(name: "a", path: "/root/a", isDirectory: true),
            makeNode(name: "untouched", path: "/root/untouched", isDirectory: true)
        ])
        fs.setListing("/root/a", entries: [
            makeNode(name: "b", path: "/root/a/b", isDirectory: true),
            makeNode(name: "deletedDir", path: "/root/a/deletedDir", isDirectory: true)
        ])
        fs.setListing("/root/a/b", entries: [
            makeNode(name: "existing.bin", path: "/root/a/b/existing.bin", allocatedSize: 1000, logicalSize: 1000)
        ])
        fs.setListing("/root/a/deletedDir", entries: [
            makeNode(name: "locked", path: "/root/a/deletedDir/locked", isDirectory: true),
            makeNode(name: "gone.bin", path: "/root/a/deletedDir/gone.bin", allocatedSize: 5000, logicalSize: 5000)
        ])
        fs.setListing("/root/a/deletedDir/locked", entries: [], unreadableReason: "No permission")
        fs.setListing("/root/untouched", entries: [
            makeNode(name: "keep.bin", path: "/root/untouched/keep.bin", allocatedSize: 20_000, logicalSize: 18_000),
            makeNode(name: "untouchedLocked", path: "/root/untouched/untouchedLocked", isDirectory: true)
        ])
        fs.setListing("/root/untouched/untouchedLocked", entries: [], unreadableReason: "SIP protected")

        let scanner = DiskScanner(fileSystem: fs)
        let config = ScanConfiguration(rootPath: root)
        let initialTree = try await scanner.scan(configuration: config)

        #expect(initialTree.totalAllocatedSize == 1000 + 5000 + 20_000)
        #expect(initialTree.unreadableAreas.count == 2)

        // No-op on empty or out-of-root changedPaths
        fs.clearRecordedListCalls()
        let unchanged1 = try await scanner.incrementalRescan(
            previousTree: initialTree,
            changedPaths: [],
            configuration: config
        )
        #expect(unchanged1.totalAllocatedSize == initialTree.totalAllocatedSize)
        #expect(fs.recordedListCalls().isEmpty)

        let unchanged2 = try await scanner.incrementalRescan(
            previousTree: initialTree,
            changedPaths: ["/elsewhere/file.txt"],
            configuration: config
        )
        #expect(unchanged2.totalAllocatedSize == initialTree.totalAllocatedSize)
        #expect(fs.recordedListCalls().isEmpty)

        // 1. Modify existing file, add a new file in /root/a/b, and delete /root/a/deletedDir
        fs.setListing("/root/a/b", entries: [
            makeNode(name: "existing.bin", path: "/root/a/b/existing.bin", allocatedSize: 3000, logicalSize: 3000),
            makeNode(name: "added.bin", path: "/root/a/b/added.bin", allocatedSize: 4000, logicalSize: 3500)
        ])
        fs.removeItem(at: "/root/a/deletedDir")
        fs.setListing("/root/a", entries: [
            makeNode(name: "b", path: "/root/a/b", isDirectory: true)
        ])

        fs.clearRecordedListCalls()
        let updatedTree = try await scanner.incrementalRescan(
            previousTree: initialTree,
            changedPaths: [
                "/root/a/b/existing.bin",
                "/root/a/b/added.bin",
                "/root/a/deletedDir"
            ],
            configuration: config
        )

        let listCalls1 = fs.recordedListCalls()
        #expect(listCalls1 == ["/root/a/b"]) // untouched and deletedDir were not listed
        #expect(!listCalls1.contains("/root/untouched"))
        #expect(!listCalls1.contains("/root"))

        #expect(updatedTree.findNode(byPath: "/root/a/b/added.bin") != nil)
        #expect(updatedTree.findNode(byPath: "/root/a/deletedDir") == nil)
        #expect(updatedTree.findNode(byPath: "/root/untouched/keep.bin") != nil)

        let aID = try #require(updatedTree.findNode(byPath: "/root/a"))
        let bID = try #require(updatedTree.findNode(byPath: "/root/a/b"))
        let untouchedID = try #require(updatedTree.findNode(byPath: "/root/untouched"))
        #expect(updatedTree.node(id: bID)?.allocatedSize == 7000)
        #expect(updatedTree.node(id: aID)?.allocatedSize == 7000)
        #expect(updatedTree.node(id: untouchedID)?.allocatedSize == 20_000)
        #expect(updatedTree.totalAllocatedSize == 27_000)
        #expect(updatedTree.totalLogicalSize == 3000 + 3500 + 18_000)

        // Verify stale unreadable area under deletedDir was pruned, untouched one preserved
        #expect(updatedTree.unreadableAreas.count == 1)
        #expect(updatedTree.unreadableAreas[0].path == "/root/untouched/untouchedLocked")

        // Verify parentID < childID invariant across all nodes
        for idx in 1..<updatedTree.nodes.count {
            #expect(updatedTree.nodes[idx].parent < NodeID(idx))
        }

        // 2. Overlapping dirty paths (/root/a and /root/a/b/added.bin) collapse to /root/a
        fs.setListing("/root/a", entries: [
            makeNode(name: "b", path: "/root/a/b", isDirectory: true),
            makeNode(name: "sibling.bin", path: "/root/a/sibling.bin", allocatedSize: 1000, logicalSize: 1000)
        ])
        fs.setListing("/root/a/b", entries: [
            makeNode(name: "existing.bin", path: "/root/a/b/existing.bin", allocatedSize: 3000, logicalSize: 3000),
            makeNode(name: "added.bin", path: "/root/a/b/added.bin", allocatedSize: 5000, logicalSize: 5000)
        ])

        fs.clearRecordedListCalls()
        let collapsedTree = try await scanner.incrementalRescan(
            previousTree: updatedTree,
            changedPaths: [
                "/root/a",
                "/root/a/b",
                "/root/a/b/added.bin"
            ],
            configuration: config
        )

        let listCalls2 = fs.recordedListCalls()
        #expect(Set(listCalls2) == ["/root/a", "/root/a/b"])
        #expect(listCalls2.count == 2) // /root/a/b was scanned once as part of /root/a, not twice
        #expect(!listCalls2.contains("/root/untouched"))
        #expect(collapsedTree.totalAllocatedSize == 3000 + 5000 + 1000 + 20_000)
        #expect(collapsedTree.findNode(byPath: "/root/a/sibling.bin") != nil)
    }

    // MARK: 9. Similar-Photo Detection (P2)

    @Test("ScanQueryEngine.findSimilarPhotos clusters dHashes within maxHammingDistance and separates distinct images")
    func similarPhotoClustering() async throws {
        final class MockImageHasher: PerceptualImageHashProvider, @unchecked Sendable {
            private let hashes: [String: UInt64]
            init(hashes: [String: UInt64]) {
                self.hashes = hashes
            }
            func computeDHash64(at path: String) -> UInt64? {
                hashes[path]
            }
        }

        let fs = MockScannerFS()
        let root = "/photos"
        fs.setRoot(makeNode(name: "photos", path: root, isDirectory: true))

        // Group A: 3 similar images (distances 0, 3, 3 <= 8), total = 450_000, savings = 250_000
        let hashA1: UInt64 = 0x0000_0000_0000_0000
        let hashA2: UInt64 = 0x0000_0000_0000_0000 // dist 0 from A1
        let hashA3: UInt64 = 0x0000_0000_0000_0007 // dist 3 from A1

        // Group B: 2 similar images at exact boundary distance 8 (savings = 100_000)
        let hashB1: UInt64 = 0xFFFF_0000_0000_0000
        let hashB2: UInt64 = 0xFFFF_0000_0000_00FF // dist 8 from B1

        // Distinct image at distance 9 from B1, distance 17 from B2, and >8 from A1 (should NOT merge)
        let trueDistinctHash: UInt64 = 0xFFFF_0000_0001_FF00

        let entries: [FileEntryMetadata] = [
            makeNode(name: "a1.jpg", path: "\(root)/a1.jpg", allocatedSize: 200_000),
            makeNode(name: "a2.jpg", path: "\(root)/a2.jpg", allocatedSize: 150_000),
            makeNode(name: "a3.heic", path: "\(root)/a3.heic", allocatedSize: 100_000),
            makeNode(name: "b1.png", path: "\(root)/b1.png", allocatedSize: 120_000),
            makeNode(name: "b2.png", path: "\(root)/b2.png", allocatedSize: 100_000),
            makeNode(name: "distinct.jpg", path: "\(root)/distinct.jpg", allocatedSize: 300_000),
            // Should be ignored: below minFileSize, cloud placeholder, symlink, and non-image
            makeNode(name: "tiny.jpg", path: "\(root)/tiny.jpg", allocatedSize: 10_000),
            makeNode(name: "cloud.jpg", path: "\(root)/cloud.jpg", allocatedSize: 200_000, isCloudPlaceholder: true),
            makeNode(name: "link.jpg", path: "\(root)/link.jpg", allocatedSize: 200_000, isSymlink: true),
            makeNode(name: "notes.txt", path: "\(root)/notes.txt", allocatedSize: 200_000)
        ]
        fs.setListing(root, entries: entries)

        let hasher = MockImageHasher(hashes: [
            "\(root)/a1.jpg": hashA1,
            "\(root)/a2.jpg": hashA2,
            "\(root)/a3.heic": hashA3,
            "\(root)/b1.png": hashB1,
            "\(root)/b2.png": hashB2,
            "\(root)/distinct.jpg": trueDistinctHash,
            "\(root)/tiny.jpg": hashA1,
            "\(root)/cloud.jpg": hashA1,
            "\(root)/link.jpg": hashA1,
            "\(root)/notes.txt": hashA1
        ])

        let tree = try await DiskScanner(fileSystem: fs).scan(configuration: ScanConfiguration(rootPath: root))
        let groups = await ScanQueryEngine.findSimilarPhotos(
            in: tree,
            imageHasher: hasher,
            maxHammingDistance: 8,
            minFileSize: 50_000
        )

        #expect(groups.count == 2)

        // Sorted by potentialSavingsBytes descending: Group A (250_000) > Group B (100_000)
        #expect(Set(groups[0].paths) == ["\(root)/a1.jpg", "\(root)/a2.jpg", "\(root)/a3.heic"])
        #expect(groups[0].totalBytes == 450_000)
        #expect(groups[0].potentialSavingsBytes == 250_000)
        #expect(groups[0].maxHammingDistance == 3)

        #expect(Set(groups[1].paths) == ["\(root)/b1.png", "\(root)/b2.png"])
        #expect(groups[1].totalBytes == 220_000)
        #expect(groups[1].potentialSavingsBytes == 100_000)
        #expect(groups[1].maxHammingDistance == 8)
    }
}
