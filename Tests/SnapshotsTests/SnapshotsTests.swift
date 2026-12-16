import Foundation
import PlatformAbstraction
import ScannerCore
import XCTest
@testable import Snapshots

final class SnapshotsTests: XCTestCase {
    private func makeTestTree(
        rootPath: String = "/Users/alice",
        scannedAt: Date = Date(),
        cachesSize: UInt64,
        downloadsSize: UInt64,
        extraDirName: String? = nil,
        extraDirSize: UInt64 = 0,
        includeDocuments: Bool = true
    ) -> ScanTree {
        var pool = StringPool()
        let rootNameID = pool.intern("alice")
        let cachesNameID = pool.intern("Caches")
        let downloadsNameID = pool.intern("Downloads")
        let docsNameID = pool.intern("Documents")
        let file1NameID = pool.intern("big.zip")
        let extraNameID = extraDirName.map { pool.intern($0) }

        // Build nodes with sibling links
        // Node 0: root
        // Node 1: Caches (dir)
        // Node 2: Downloads (dir)
        // Node 3: Downloads/big.zip (file)
        // Optional Node 4: Documents (dir)
        // Optional Node 5: extraDir (dir)
        var nodes: [ScanNode] = []
        let docsSize: UInt64 = includeDocuments ? 500 : 0
        let totalSize = cachesSize + downloadsSize + docsSize + extraDirSize

        nodes.append(ScanNode(
            nameID: rootNameID,
            parent: invalidNodeID,
            firstChild: 1,
            nextSibling: invalidNodeID,
            allocatedSize: totalSize,
            logicalSize: totalSize,
            itemCount: 4,
            modificationTime: ScanTree.clampedTimestamp(scannedAt.timeIntervalSince1970),
            flags: [.isDirectory],
            kind: .folder,
            depth: 0
        ))

        let cachesNext: NodeID = 2
        nodes.append(ScanNode(
            nameID: cachesNameID,
            parent: 0,
            firstChild: invalidNodeID,
            nextSibling: cachesNext,
            allocatedSize: cachesSize,
            logicalSize: cachesSize,
            itemCount: 1,
            modificationTime: ScanTree.clampedTimestamp(scannedAt.timeIntervalSince1970),
            flags: [.isDirectory],
            kind: .cache,
            depth: 1
        ))

        var nextAfterDownloads: NodeID = invalidNodeID
        if includeDocuments {
            nextAfterDownloads = 4
        } else if extraNameID != nil {
            nextAfterDownloads = 4
        }

        nodes.append(ScanNode(
            nameID: downloadsNameID,
            parent: 0,
            firstChild: 3,
            nextSibling: nextAfterDownloads,
            allocatedSize: downloadsSize,
            logicalSize: downloadsSize,
            itemCount: 1,
            modificationTime: ScanTree.clampedTimestamp(scannedAt.timeIntervalSince1970),
            flags: [.isDirectory],
            kind: .folder,
            depth: 1
        ))

        nodes.append(ScanNode(
            nameID: file1NameID,
            parent: 2,
            firstChild: invalidNodeID,
            nextSibling: invalidNodeID,
            allocatedSize: downloadsSize,
            logicalSize: downloadsSize,
            itemCount: 1,
            modificationTime: ScanTree.clampedTimestamp(scannedAt.timeIntervalSince1970),
            flags: [],
            kind: .archive,
            depth: 2
        ))

        if includeDocuments {
            let docsNext: NodeID = extraNameID != nil ? 5 : invalidNodeID
            nodes.append(ScanNode(
                nameID: docsNameID,
                parent: 0,
                firstChild: invalidNodeID,
                nextSibling: docsNext,
                allocatedSize: docsSize,
                logicalSize: docsSize,
                itemCount: 1,
                modificationTime: ScanTree.clampedTimestamp(scannedAt.timeIntervalSince1970),
                flags: [.isDirectory],
                kind: .folder,
                depth: 1
            ))
        }

        if let extraNameID {
            nodes.append(ScanNode(
                nameID: extraNameID,
                parent: 0,
                firstChild: invalidNodeID,
                nextSibling: invalidNodeID,
                allocatedSize: extraDirSize,
                logicalSize: extraDirSize,
                itemCount: 1,
                modificationTime: ScanTree.clampedTimestamp(scannedAt.timeIntervalSince1970),
                flags: [.isDirectory],
                kind: .folder,
                depth: 1
            ))
        }

        return ScanTree(
            rootID: 0,
            rootPath: rootPath,
            nodes: nodes,
            stringPool: pool,
            scannedAt: scannedAt,
            durationSeconds: 1.25
        )
    }

    func testSnapshotStoreSaveListLoadDeleteAndTimeline() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("reclaim-snapshots-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = SnapshotStore(storageDirectory: tempDir)
        let now = Date()
        let olderDate = now.addingTimeInterval(-5 * 86_400)
        let tooOldDate = now.addingTimeInterval(-40 * 86_400)

        let tree1 = makeTestTree(scannedAt: tooOldDate, cachesSize: 1_000, downloadsSize: 2_000)
        let tree2 = makeTestTree(scannedAt: olderDate, cachesSize: 1_500, downloadsSize: 2_500)
        let tree3 = makeTestTree(scannedAt: now, cachesSize: 3_000, downloadsSize: 2_000)

        let meta1 = try await store.save(tree: tree1, title: "Old Scan")
        let meta2 = try await store.save(tree: tree2, title: "Last Week")
        let meta3 = try await store.save(tree: tree3, title: nil)

        XCTAssertEqual(meta3.title, "alice")
        XCTAssertEqual(meta3.totalAllocatedBytes, 5_500)

        let listed = try await store.listSnapshots()
        XCTAssertEqual(listed.map(\.id), [meta3.id, meta2.id, meta1.id])

        let loadedTree = try await store.loadTree(id: meta2.id)
        XCTAssertEqual(loadedTree.totalAllocatedSize, 4_500)

        let timeline30 = try await store.timelinePoints(forRootPath: "/Users/alice", days: 30)
        XCTAssertEqual(timeline30.map(\.snapshotID), [meta2.id, meta3.id])

        try await store.deleteSnapshot(id: meta1.id)
        let afterDelete = try await store.listSnapshots()
        XCTAssertEqual(afterDelete.count, 2)
    }

    func testScanComparatorDetectsAddedRemovedGrewShrank() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("reclaim-compare-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = SnapshotStore(storageDirectory: tempDir)
        let olderTree = makeTestTree(
            scannedAt: Date().addingTimeInterval(-3600),
            cachesSize: 1_000,
            downloadsSize: 5_000,
            extraDirName: nil,
            includeDocuments: true
        )
        let newerTree = makeTestTree(
            scannedAt: Date(),
            cachesSize: 4_000,
            downloadsSize: 2_000,
            extraDirName: "DerivedData",
            extraDirSize: 8_000,
            includeDocuments: false
        )

        let olderMeta = try await store.save(tree: olderTree, title: "Before")
        let newerMeta = try await store.save(tree: newerTree, title: "After")

        let summary = ScanComparator.compare(
            older: olderTree,
            olderMeta: olderMeta,
            newer: newerTree,
            newerMeta: newerMeta,
            maxDepth: 3
        )

        // Older total = 1000 + 5000 + 500 = 6500; Newer total = 4000 + 2000 + 8000 = 14000; Net = +7500
        XCTAssertEqual(summary.netDeltaBytes, 7_500)
        XCTAssertEqual(summary.entries.first?.path, "/Users/alice/DerivedData")
        XCTAssertEqual(summary.entries.first?.status, .added)

        let byPath = Dictionary(uniqueKeysWithValues: summary.entries.map { ($0.path, $0) })
        XCTAssertEqual(byPath["/Users/alice/Caches"]?.status, .grew)
        XCTAssertEqual(byPath["/Users/alice/Caches"]?.deltaBytes, 3_000)
        XCTAssertEqual(byPath["/Users/alice/Downloads"]?.status, .shrank)
        XCTAssertEqual(byPath["/Users/alice/Downloads"]?.deltaBytes, -3_000)
        XCTAssertEqual(byPath["/Users/alice/Documents"]?.status, .removed)
        XCTAssertEqual(byPath["/Users/alice/Documents"]?.deltaBytes, -500)
    }

    func testScanExporterCSVAndJSON() throws {
        let tree = makeTestTree(cachesSize: 1_000, downloadsSize: 2_000)
        let csv = ScanExporter.exportCSV(tree: tree, maxNodes: 3)
        let lines = csv.split(separator: "\n")
        // Header + 3 nodes max
        XCTAssertEqual(lines.count, 4)
        XCTAssertTrue(lines[0].contains("path,name,is_directory,allocated_bytes"))

        let jsonData = try ScanExporter.exportJSON(tree: tree, maxDepth: 1)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(ExportedScanReport.self, from: jsonData)
        XCTAssertEqual(decoded.rootPath, "/Users/alice")
        XCTAssertEqual(decoded.totalAllocatedBytes, 3_500)
        // Depth 1 includes direct children (Caches, Downloads, Documents), without depth-2 big.zip
        XCTAssertEqual(decoded.root?.children.count, 3)
        for child in decoded.root?.children ?? [] {
            XCTAssertTrue(child.children.isEmpty)
        }
    }
}
