import CoreGraphics
import Darwin
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PlatformAbstraction
@testable import ReclaimPlatformMacOS

@Suite("ReclaimPlatformMacOS Integration Tests")
struct ReclaimPlatformMacOSTests {

    private func makeTempDir(prefix: String = "reclaim-macos-tests") throws -> String {
        let dir = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return (dir as NSString).standardizingPath
    }

    // MARK: - MacOSFileSystemProvider

    @Test("getattrlistbulk listDirectory matches statItem for files and subdirectories")
    func listDirectoryMatchesStatItem() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let subDir = "\(tempDir)/subdir"
        try FileManager.default.createDirectory(atPath: subDir, withIntermediateDirectories: false)

        let fileA = "\(tempDir)/alpha.txt"
        let payloadA = Data(repeating: 0x41, count: 8192)
        try payloadA.write(to: URL(fileURLWithPath: fileA))

        let emptyFile = "\(tempDir)/empty.bin"
        try Data().write(to: URL(fileURLWithPath: emptyFile))

        let fs = MacOSFileSystemProvider()
        let listing = try fs.listDirectory(at: tempDir)
        #expect(listing.unreadableReason == nil)

        let byName = Dictionary(uniqueKeysWithValues: listing.entries.map { ($0.name, $0) })
        #expect(byName.count == 3)

        for (name, bulkMeta) in byName {
            let itemPath = "\(tempDir)/\(name)"
            let statMeta = try fs.statItem(at: itemPath)

            #expect(bulkMeta.name == statMeta.name)
            #expect(bulkMeta.path == statMeta.path)
            #expect(bulkMeta.isDirectory == statMeta.isDirectory)
            #expect(bulkMeta.isSymlink == statMeta.isSymlink)
            #expect(bulkMeta.logicalSize == statMeta.logicalSize)
            #expect(bulkMeta.allocatedSize == statMeta.allocatedSize)
            #expect(bulkMeta.inode == statMeta.inode)
            #expect(bulkMeta.deviceID == statMeta.deviceID)
            if !bulkMeta.isDirectory {
                #expect(bulkMeta.linkCount == statMeta.linkCount)
            }
            #expect(bulkMeta.isHidden == statMeta.isHidden)
        }

        let alpha = try #require(byName["alpha.txt"])
        #expect(!alpha.isDirectory)
        #expect(alpha.logicalSize == 8192)
        #expect(alpha.allocatedSize >= 8192)

        let sub = try #require(byName["subdir"])
        #expect(sub.isDirectory)
        #expect(sub.allocatedSize == 0)

        let empty = try #require(byName["empty.bin"])
        #expect(empty.logicalSize == 0)
    }

    @Test("Detects hidden dotfiles and UF_HIDDEN flag")
    func hiddenDotfileAndUFHidden() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let dotfile = "\(tempDir)/.hidden_config"
        let flaggedFile = "\(tempDir)/finder_hidden.txt"
        let visibleFile = "\(tempDir)/visible.txt"

        try Data("dot".utf8).write(to: URL(fileURLWithPath: dotfile))
        try Data("flag".utf8).write(to: URL(fileURLWithPath: flaggedFile))
        try Data("vis".utf8).write(to: URL(fileURLWithPath: visibleFile))

        #expect(chflags(flaggedFile, UInt32(UF_HIDDEN)) == 0)

        let fs = MacOSFileSystemProvider()
        let listing = try fs.listDirectory(at: tempDir)
        let byName = Dictionary(uniqueKeysWithValues: listing.entries.map { ($0.name, $0) })

        #expect(byName[".hidden_config"]?.isHidden == true)
        #expect(byName["finder_hidden.txt"]?.isHidden == true)
        #expect(byName["visible.txt"]?.isHidden == false)

        #expect(try fs.statItem(at: dotfile).isHidden == true)
        #expect(try fs.statItem(at: flaggedFile).isHidden == true)
        #expect(try fs.statItem(at: visibleFile).isHidden == false)
    }

    @Test("Does not follow symlinks in listDirectory or statItem")
    func symlinkNonFollowing() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let targetDir = "\(tempDir)/real_dir"
        try FileManager.default.createDirectory(atPath: targetDir, withIntermediateDirectories: false)
        let targetFile = "\(targetDir)/big.bin"
        try Data(repeating: 0x5A, count: 16_384).write(to: URL(fileURLWithPath: targetFile))

        let dirSymlink = "\(tempDir)/link_to_dir"
        let fileSymlink = "\(tempDir)/link_to_file"
        try FileManager.default.createSymbolicLink(atPath: dirSymlink, withDestinationPath: targetDir)
        try FileManager.default.createSymbolicLink(atPath: fileSymlink, withDestinationPath: targetFile)

        let fs = MacOSFileSystemProvider()
        let listing = try fs.listDirectory(at: tempDir)
        let byName = Dictionary(uniqueKeysWithValues: listing.entries.map { ($0.name, $0) })

        let dirLinkMeta = try #require(byName["link_to_dir"])
        #expect(dirLinkMeta.isSymlink == true)
        #expect(dirLinkMeta.isDirectory == false)
        #expect(dirLinkMeta.allocatedSize == 0)

        let fileLinkMeta = try #require(byName["link_to_file"])
        #expect(fileLinkMeta.isSymlink == true)
        #expect(fileLinkMeta.isDirectory == false)
        #expect(fileLinkMeta.allocatedSize == 0)

        let statDirLink = try fs.statItem(at: dirSymlink)
        #expect(statDirLink.isSymlink == true)
        #expect(statDirLink.isDirectory == false)
    }

    @Test("Reports hard links with linkCount == 2 and matching inode")
    func hardLinkMetadata() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let pathA = "\(tempDir)/original.dat"
        let pathB = "\(tempDir)/hardlink.dat"
        try Data(repeating: 0x33, count: 4096).write(to: URL(fileURLWithPath: pathA))
        #expect(link(pathA, pathB) == 0)

        let fs = MacOSFileSystemProvider()
        let listing = try fs.listDirectory(at: tempDir)
        let byName = Dictionary(uniqueKeysWithValues: listing.entries.map { ($0.name, $0) })

        let metaA = try #require(byName["original.dat"])
        let metaB = try #require(byName["hardlink.dat"])

        #expect(metaA.linkCount == 2)
        #expect(metaB.linkCount == 2)
        #expect(metaA.inode != 0)
        #expect(metaA.inode == metaB.inode)
        #expect(metaA.deviceID == metaB.deviceID)
    }

    @Test("Reports chmod 000 unreadable directory cleanly")
    func unreadableDirectoryReporting() throws {
        let tempDir = try makeTempDir()
        let lockedDir = "\(tempDir)/locked"
        try FileManager.default.createDirectory(atPath: lockedDir, withIntermediateDirectories: false)
        try Data("secret".utf8).write(to: URL(fileURLWithPath: "\(lockedDir)/file.txt"))

        #expect(chmod(lockedDir, 0o000) == 0)
        defer {
            _ = chmod(lockedDir, 0o755)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        // Note: if running as root (uid == 0), chmod 000 may still be readable by the kernel.
        if geteuid() != 0 {
            let fs = MacOSFileSystemProvider()
            let listing = try fs.listDirectory(at: lockedDir)
            #expect(listing.entries.isEmpty)
            #expect(listing.unreadableReason != nil)
        }
    }

    @Test("Detects APFS firmlink duplicates on /System/Volumes/Data when scanning /")
    func firmlinkDuplicateDetection() {
        let fs = MacOSFileSystemProvider()
        #expect(fs.isFirmlinkedDuplicate(path: "/System/Volumes/Data", rootPath: "/") == true)
        #expect(fs.isFirmlinkedDuplicate(path: "/System/Volumes/Data/Users", rootPath: "/") == true)
        #expect(fs.isFirmlinkedDuplicate(path: "/System/Volumes/VM", rootPath: "/") == true)
        #expect(fs.isFirmlinkedDuplicate(path: "/Users", rootPath: "/") == false)
        #expect(fs.isFirmlinkedDuplicate(path: "/System/Volumes/Data", rootPath: "/Users") == false)
    }

    @Test("moveItem and compressItem create valid moved targets and zip archives")
    func moveAndCompressItem() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let fs = MacOSFileSystemProvider()
        let srcFile = "\(tempDir)/source.txt"
        let payload = Data("hello reclaim archive".utf8)
        try payload.write(to: URL(fileURLWithPath: srcFile))

        let movedFile = "\(tempDir)/nested/dest/moved.txt"
        try fs.moveItem(from: srcFile, to: movedFile)
        #expect(!fs.exists(at: srcFile))
        #expect(fs.exists(at: movedFile))
        #expect(try Data(contentsOf: URL(fileURLWithPath: movedFile)) == payload)

        let archivePath = "\(tempDir)/archives/moved.zip"
        try fs.compressItem(at: movedFile, to: archivePath)
        #expect(fs.exists(at: archivePath))

        let archiveData = try Data(contentsOf: URL(fileURLWithPath: archivePath))
        #expect(archiveData.count > 22)
        // ZIP local file header magic bytes: PK\x03\x04
        #expect(archiveData.prefix(4) == Data([0x50, 0x4B, 0x03, 0x04]))

        // Validate archive integrity with /usr/bin/unzip -t
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-t", archivePath]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        proc.waitUntilExit()
        #expect(proc.terminationStatus == 0)
    }

    // MARK: - MacOSTrashProvider

    @Test("MacOSTrashProvider moves to Trash, restores via TrashReceipt, and deletes permanently")
    func trashRestoreAndPermanentDelete() throws {
        let tempDir = try makeTempDir()
        var residualTrashPath: String?
        defer {
            if let residualTrashPath {
                try? FileManager.default.removeItem(atPath: residualTrashPath)
            }
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        let trash = MacOSTrashProvider()
        let fs = MacOSFileSystemProvider()

        let filePath = "\(tempDir)/trash-roundtrip.txt"
        let payload = Data("recoverable content".utf8)
        try payload.write(to: URL(fileURLWithPath: filePath))

        let receipt = try trash.moveToTrash(at: filePath, allocatedSize: UInt64(payload.count))
        residualTrashPath = receipt.trashedPath

        #expect(!fs.exists(at: filePath))
        #expect(fs.exists(at: receipt.trashedPath))
        #expect(receipt.originalPath == filePath)
        #expect(receipt.allocatedSize == UInt64(payload.count))

        try trash.restore(receipt: receipt)
        residualTrashPath = nil

        #expect(fs.exists(at: filePath))
        #expect(!fs.exists(at: receipt.trashedPath))
        #expect(try Data(contentsOf: URL(fileURLWithPath: filePath)) == payload)

        try trash.deletePermanently(at: filePath)
        #expect(!fs.exists(at: filePath))

        #expect(throws: PlatformError.self) {
            try trash.deletePermanently(at: filePath)
        }
    }

    // MARK: - MacOSVolumeInfoProvider

    @Test("MacOSVolumeInfoProvider returns startup volume / with positive totalBytes")
    func volumeInfoStartupVolume() throws {
        let provider = MacOSVolumeInfoProvider()
        let volumes = try provider.listVolumes()
        #expect(!volumes.isEmpty)

        let startup = try #require(volumes.first { $0.mountPath == "/" })
        #expect(startup.isStartupVolume == true)
        #expect(startup.totalBytes > 0)
        #expect(startup.availableBytes <= startup.totalBytes)

        let tempVol = try provider.volumeInfo(for: NSTemporaryDirectory())
        #expect(tempVol != nil)
        #expect((tempVol?.totalBytes ?? 0) > 0)
    }

    // MARK: - MacOSPermissionsProvider

    @Test("MacOSPermissionsProvider fullDiskAccessStatus returns a valid FDAStatus")
    func permissionsStatusCheck() {
        let provider = MacOSPermissionsProvider()
        let status = provider.fullDiskAccessStatus()
        #expect(status == .granted || status == .denied || status == .unknown)
    }

    // MARK: - MacOSFSEventsWatcher

    @Test("MacOSFSEventsWatcher detects a newly created file in a temp directory")
    func fsEventsWatcherDetectsNewFile() async throws {
        let tempDir = try makeTempDir(prefix: "reclaim-fsevents")
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let watcher = MacOSFSEventsWatcher()
        let expectedFileName = "created-by-fsevents-\(UUID().uuidString).txt"
        let targetFilePath = "\(tempDir)/\(expectedFileName)"

        let stream = watcher.watchChanges(at: tempDir)

        let detected = try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await event in stream {
                    if event.paths.contains(where: { $0.hasSuffix("/\(expectedFileName)") }) {
                        return true
                    }
                }
                return false
            }

            group.addTask {
                try await Task.sleep(for: .milliseconds(250))
                try Data("fsevents trigger".utf8).write(to: URL(fileURLWithPath: targetFilePath))
                try await Task.sleep(for: .seconds(5))
                return false
            }

            let firstResult = try await group.next() ?? false
            group.cancelAll()
            return firstResult
        }

        #expect(detected == true)
    }

    // MARK: - MacOSSignatureProvider

    @Test("MacOSSignatureProvider verifies valid Ed25519 signatures and rejects tampering")
    func ed25519SignAndVerify() throws {
        let pair = MacOSSignatureProvider.generateKeyPairBase64()
        let message = Data("{\"version\":\"1.0.0\",\"rules\":[]}".utf8)
        let signature = try MacOSSignatureProvider.signEd25519(
            privateKeyBase64: pair.privateKeyBase64,
            message: message
        )

        let verifier = MacOSSignatureProvider()
        #expect(verifier.verifyEd25519(
            signatureBase64: signature,
            publicKeyBase64: pair.publicKeyBase64,
            message: message
        ) == true)

        // Tampered message
        let tamperedMessage = Data("{\"version\":\"1.0.1\",\"rules\":[]}".utf8)
        #expect(verifier.verifyEd25519(
            signatureBase64: signature,
            publicKeyBase64: pair.publicKeyBase64,
            message: tamperedMessage
        ) == false)

        // Wrong public key
        let otherPair = MacOSSignatureProvider.generateKeyPairBase64()
        #expect(verifier.verifyEd25519(
            signatureBase64: signature,
            publicKeyBase64: otherPair.publicKeyBase64,
            message: message
        ) == false)

        // Malformed inputs
        #expect(verifier.verifyEd25519(
            signatureBase64: "not-valid-base64!!!",
            publicKeyBase64: pair.publicKeyBase64,
            message: message
        ) == false)
    }

    // MARK: - MacOSImageHashProvider

    @Test("MacOSImageHashProvider computes low Hamming distance for similar images and high for inverted")
    func imageDHashSimilarityAndDistinctness() throws {
        let tempDir = try makeTempDir(prefix: "reclaim-dhash")
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let basePNG = "\(tempDir)/base.png"
        let resizedPNG = "\(tempDir)/resized.png"
        let invertedPNG = "\(tempDir)/inverted.png"

        try writeTestPatternPNG(to: basePNG, width: 128, height: 128, inverted: false)
        try writeTestPatternPNG(to: resizedPNG, width: 64, height: 64, inverted: false)
        try writeTestPatternPNG(to: invertedPNG, width: 128, height: 128, inverted: true)

        let hasher = MacOSImageHashProvider()
        let hBase = try #require(hasher.computeDHash64(at: basePNG))
        let hResized = try #require(hasher.computeDHash64(at: resizedPNG))
        let hInverted = try #require(hasher.computeDHash64(at: invertedPNG))

        let similarDistance = (hBase ^ hResized).nonzeroBitCount
        let distinctDistance = (hBase ^ hInverted).nonzeroBitCount

        #expect(similarDistance <= 4)
        #expect(distinctDistance > 10)
        #expect(hasher.computeDHash64(at: "\(tempDir)/missing.png") == nil)
    }

    private func writeTestPatternPNG(to path: String, width: Int, height: Int, inverted: Bool) throws {
        var pixels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                // Asymmetric gradient + diagonal block pattern to produce rich horizontal gradients.
                let nx = Double(x) / Double(max(1, width - 1))
                let ny = Double(y) / Double(max(1, height - 1))
                var val = nx * 180.0 + ny * 60.0
                if nx < 0.45 && ny < 0.5 {
                    val = max(0, val - 90.0)
                } else if nx > 0.6 && ny > 0.55 {
                    val = min(255, val + 70.0)
                }
                let byte = UInt8(max(0, min(255, Int(val.rounded()))))
                pixels[y * width + x] = inverted ? (255 - byte) : byte
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceGray()
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let cgImage = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        ))

        let url = URL(fileURLWithPath: path) as CFURL
        let dest = try #require(CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
    }

    // MARK: - MacOSPrivilegedHelperClient

    @Test("MacOSPrivilegedHelperClient helperStatus returns cleanly without crashing when unbundled")
    func privilegedHelperStatusWhenUnbundled() async {
        let client = MacOSPrivilegedHelperClient()
        let status = await client.helperStatus()
        #expect(status == .unavailable)
    }

    // MARK: - WidgetSnapshotStore

    @Test("WidgetSnapshotStore persists and loads WidgetStorageSnapshot JSON cleanly")
    func widgetSnapshotStoreRoundTrip() throws {
        let tempDir = try makeTempDir(prefix: "reclaim-widget-store")
        defer { try? FileManager.default.removeItem(atPath: tempDir) }

        let fileURL = URL(fileURLWithPath: tempDir).appendingPathComponent("widget-snapshot.json")
        let store = WidgetSnapshotStore(storageURL: fileURL, appGroupIdentifier: nil)
        #expect(store.load() == nil)

        let timestamp = Date(timeIntervalSince1970: 1_796_083_200)
        let snapshot = WidgetStorageSnapshot(
            volumeName: "Macintosh HD",
            mountPath: "/",
            totalBytes: 1_000_000_000_000,
            usedBytes: 620_000_000_000,
            availableBytes: 380_000_000_000,
            purgeableBytes: 42_000_000_000,
            safeReclaimableBytes: 18_500_000_000,
            updatedAt: timestamp
        )
        try store.save(snapshot)

        let loaded = try #require(store.load())
        #expect(loaded == snapshot)
        #expect(loaded.volumeName == "Macintosh HD")
        #expect(loaded.safeReclaimableBytes == 18_500_000_000)
        #expect(loaded.purgeableBytes == 42_000_000_000)
    }
}
