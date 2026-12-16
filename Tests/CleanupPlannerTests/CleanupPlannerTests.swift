import Foundation
import PlatformAbstraction
import RulesEngine
import ScannerCore
import XCTest
@testable import CleanupPlanner

final class MockFileSystemProvider: FileSystemProvider, @unchecked Sendable {
    private let lock = NSLock()
    let homeDirectoryPath: String
    private var items: [String: FileEntryMetadata] = [:]
    private var directories: [String: [FileEntryMetadata]] = [:]
    private var openPaths: Set<String> = []
    private var fileBytes: [String: Data] = [:]
    var movedItems: [(from: String, to: String)] = []
    var compressedItems: [(from: String, to: String)] = []

    init(homeDirectoryPath: String = "/Users/alice") {
        self.homeDirectoryPath = homeDirectoryPath
    }

    func setItem(_ meta: FileEntryMetadata) {
        lock.withLock {
            items[meta.path] = meta
        }
    }

    func setDirectoryListing(at path: String, entries: [FileEntryMetadata]) {
        lock.withLock {
            directories[path] = entries
            for entry in entries {
                items[entry.path] = entry
            }
        }
    }

    func setOpen(_ path: String, isOpen: Bool = true) {
        lock.withLock {
            if isOpen {
                openPaths.insert(path)
            } else {
                openPaths.remove(path)
            }
        }
    }

    func setFileData(_ data: Data, at path: String) {
        lock.withLock {
            fileBytes[path] = data
        }
    }

    func listDirectory(at path: String) throws -> DirectoryListing {
        lock.withLock {
            DirectoryListing(entries: directories[path] ?? [])
        }
    }

    func statItem(at path: String) throws -> FileEntryMetadata {
        try lock.withLock {
            guard let item = items[path] else {
                throw PlatformError.itemNotFound(path: path)
            }
            return item
        }
    }

    func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool { false }

    func isFileInUse(at path: String) -> Bool {
        lock.withLock {
            openPaths.contains(path)
        }
    }

    func ownerAppName(for path: String) -> String? { nil }

    func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool { false }

    func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data {
        try lock.withLock {
            guard let data = fileBytes[path] else {
                throw PlatformError.itemNotFound(path: path)
            }
            let start = Int(min(offset, UInt64(data.count)))
            let end = min(start + count, data.count)
            return data.subdata(in: start..<end)
        }
    }

    func moveItem(from sourcePath: String, to destinationPath: String) throws {
        try lock.withLock {
            guard let existing = items[sourcePath] else {
                throw PlatformError.itemNotFound(path: sourcePath)
            }
            items.removeValue(forKey: sourcePath)
            items[destinationPath] = FileEntryMetadata(
                name: (destinationPath as NSString).lastPathComponent,
                path: destinationPath,
                allocatedSize: existing.allocatedSize,
                logicalSize: existing.logicalSize,
                isDirectory: existing.isDirectory,
                modificationDate: existing.modificationDate
            )
            movedItems.append((sourcePath, destinationPath))
        }
    }

    func compressItem(at sourcePath: String, to archivePath: String) throws {
        try lock.withLock {
            guard items[sourcePath] != nil else {
                throw PlatformError.itemNotFound(path: sourcePath)
            }
            items[archivePath] = FileEntryMetadata(
                name: (archivePath as NSString).lastPathComponent,
                path: archivePath,
                allocatedSize: 128,
                logicalSize: 128,
                isDirectory: false
            )
            compressedItems.append((sourcePath, archivePath))
        }
    }

    func exists(at path: String) -> Bool {
        lock.withLock {
            items[path] != nil || directories[path] != nil
        }
    }
}

final class MockTrashProvider: TrashProvider, @unchecked Sendable {
    private let lock = NSLock()
    var trashedPaths: [String] = []
    var restoredPaths: [String] = []
    var permanentlyDeletedPaths: [String] = []

    func moveToTrash(at path: String, allocatedSize: UInt64) throws -> TrashReceipt {
        lock.withLock {
            trashedPaths.append(path)
            let name = (path as NSString).lastPathComponent
            return TrashReceipt(
                originalPath: path,
                trashedPath: "/Users/alice/.Trash/\(name)",
                allocatedSize: allocatedSize
            )
        }
    }

    func restore(receipt: TrashReceipt) throws {
        lock.withLock {
            restoredPaths.append(receipt.originalPath)
        }
    }

    func deletePermanently(at path: String) throws {
        lock.withLock {
            permanentlyDeletedPaths.append(path)
        }
    }
}

struct MockVolumeInfoProvider: VolumeInfoProvider {
    let tmStatus: TimeMachineStatus

    func listVolumes() throws -> [VolumeInfo] { [] }
    func volumeInfo(for path: String) throws -> VolumeInfo? { nil }
    func listLocalSnapshots(for mountPath: String) async throws -> [LocalSnapshotInfo] { [] }
    func timeMachineStatus() async -> TimeMachineStatus { tmStatus }
}

final class CleanupPlannerTests: XCTestCase {
    func testSafetyGuardHardBlocksSystemAndMediaPaths() {
        let fs = MockFileSystemProvider(homeDirectoryPath: "/Users/alice")
        let guardInstance = SafetyGuard(appBundlePath: "/Applications/Reclaim.app")
        let oldTimestamp = Date().addingTimeInterval(-72 * 3600).timeIntervalSince1970

        let blockedPaths = [
            "/",
            "/System",
            "/System/Applications/Safari.app",
            "/System/Library/CoreServices",
            "/usr/bin/env",
            "/bin/zsh",
            "/sbin/mount",
            "/etc/hosts",
            "/var",
            "/private/var/db/uuidtext",
            "/private/var/vm/sleepimage",
            "/Library/Apple/System",
            "/Library/Extensions/Foo.kext",
            "/Library/Frameworks/Python.framework",
            "/Library/Security/Policy.plist",
            "/Library/Preferences/SystemConfiguration/preferences.plist",
            "/dev",
            "/cores",
            "/Applications/Reclaim.app",
            "/Applications/Reclaim.app/Contents/MacOS/Reclaim",
            "/Users/alice/Pictures/Photos Library.photoslibrary",
            "/Users/alice/Pictures/Photos Library.photoslibrary/database/Photos.sqlite",
            "/Users/alice/Music/Music.musiclibrary",
            "/Users/alice/Movies/TV.tvlibrary",
            "/Users/alice/Library/Mail",
            "/Users/alice/Library/Mail/V10/Inbox.mbox",
            "/Users/alice/Library/Messages/chat.db",
            "/Users/alice/Library/Messages/chat.db-wal"
        ]

        for path in blockedPaths {
            let verdict = guardInstance.evaluate(
                path: path,
                isPermanentDelete: true,
                isExplicitUserSelection: true,
                fileSystem: fs
            )
            XCTAssertTrue(verdict.isBlocked, "Expected \(path) to be hard-blocked, got \(verdict)")
        }

        // Mail Downloads exception should be allowed
        let mailAttachment = "/Users/alice/Library/Mail/V10/Mail Downloads/archive.zip"
        fs.setItem(FileEntryMetadata(
            name: "archive.zip",
            path: mailAttachment,
            allocatedSize: 1024,
            logicalSize: 1024,
            isDirectory: false,
            modificationDate: oldTimestamp
        ))
        let mailVerdict = guardInstance.evaluate(
            path: mailAttachment,
            isPermanentDelete: false,
            isExplicitUserSelection: true,
            fileSystem: fs
        )
        XCTAssertEqual(mailVerdict, .allowed)
    }

    func testSafetyGuardBlocksOpenFilesAndWarnsRecentOrAppOrDocs() {
        let now = Date()
        let fs = MockFileSystemProvider(homeDirectoryPath: "/Users/alice")
        let openPath = "/Users/alice/Library/Caches/com.foo/active.db"
        fs.setOpen(openPath, isOpen: true)

        let openVerdict = SafetyGuard.evaluate(
            path: openPath,
            isPermanentDelete: false,
            isExplicitUserSelection: true,
            fileSystem: fs,
            now: now
        )
        XCTAssertEqual(
            openVerdict,
            .blocked(category: .openFile, reason: "File is currently open or in use by a running process.")
        )

        let recentPath = "/Users/alice/Library/Caches/com.foo/recent.cache"
        fs.setItem(FileEntryMetadata(
            name: "recent.cache",
            path: recentPath,
            allocatedSize: 4096,
            logicalSize: 4096,
            isDirectory: false,
            modificationDate: now.addingTimeInterval(-3600).timeIntervalSince1970
        ))
        let recentVerdict = SafetyGuard.evaluate(
            path: recentPath,
            isPermanentDelete: false,
            isExplicitUserSelection: true,
            fileSystem: fs,
            now: now
        )
        XCTAssertTrue(recentVerdict.requiresWarning)

        let appPath = "/Applications/OldApp.app"
        fs.setItem(FileEntryMetadata(
            name: "OldApp.app",
            path: appPath,
            allocatedSize: 50_000_000,
            logicalSize: 50_000_000,
            isDirectory: true,
            isPackage: true,
            modificationDate: now.addingTimeInterval(-90 * 86400).timeIntervalSince1970
        ))
        let appVerdict = SafetyGuard.evaluate(
            path: appPath,
            isPermanentDelete: false,
            isExplicitUserSelection: true,
            fileSystem: fs,
            now: now
        )
        XCTAssertTrue(appVerdict.requiresWarning)

        let docPath = "/Users/alice/Documents/Taxes2025.pdf"
        fs.setItem(FileEntryMetadata(
            name: "Taxes2025.pdf",
            path: docPath,
            allocatedSize: 2048,
            logicalSize: 2048,
            isDirectory: false,
            modificationDate: now.addingTimeInterval(-90 * 86400).timeIntervalSince1970
        ))
        let docImplicit = SafetyGuard.evaluate(
            path: docPath,
            isPermanentDelete: false,
            isExplicitUserSelection: false,
            fileSystem: fs,
            now: now
        )
        XCTAssertTrue(docImplicit.requiresWarning)

        let docExplicit = SafetyGuard.evaluate(
            path: docPath,
            isPermanentDelete: false,
            isExplicitUserSelection: true,
            fileSystem: fs,
            now: now
        )
        XCTAssertEqual(docExplicit, .allowed)
        XCTAssertFalse(SafetyGuard.protectedAreasDocumentation.isEmpty)
    }

    func testFindAppLeftoversUsesBundleIDAndAppName() throws {
        let fs = MockFileSystemProvider(homeDirectoryPath: "/Users/alice")
        let plistDict: [String: Any] = [
            "CFBundleIdentifier": "com.example.WidgetStudio",
            "CFBundleName": "WidgetStudio"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        fs.setFileData(plistData, at: "/Applications/WidgetStudio.app/Contents/Info.plist")

        fs.setDirectoryListing(
            at: "/Users/alice/Library/Application Support",
            entries: [
                FileEntryMetadata(name: "WidgetStudio", path: "/Users/alice/Library/Application Support/WidgetStudio", allocatedSize: 5000, logicalSize: 5000, isDirectory: true),
                FileEntryMetadata(name: "UnrelatedApp", path: "/Users/alice/Library/Application Support/UnrelatedApp", allocatedSize: 9000, logicalSize: 9000, isDirectory: true)
            ]
        )
        fs.setDirectoryListing(
            at: "/Users/alice/Library/Preferences",
            entries: [
                FileEntryMetadata(name: "com.example.WidgetStudio.plist", path: "/Users/alice/Library/Preferences/com.example.WidgetStudio.plist", allocatedSize: 1024, logicalSize: 1024, isDirectory: false)
            ]
        )

        let leftovers = SafetyGuard().findAppLeftovers(forAppAt: "/Applications/WidgetStudio.app", fileSystem: fs)
        XCTAssertEqual(leftovers.map(\.path), [
            "/Users/alice/Library/Application Support/WidgetStudio",
            "/Users/alice/Library/Preferences/com.example.WidgetStudio.plist"
        ])
    }

    func testCollectorManagerDryRunExecuteUndoAndExport() async throws {
        let fs = MockFileSystemProvider(homeDirectoryPath: "/Users/alice")
        let oldTimestamp = Date().addingTimeInterval(-72 * 3600).timeIntervalSince1970
        let safeCachePath = "/Users/alice/Library/Caches/com.foo/cache.bin"
        let recentCachePath = "/Users/alice/Library/Caches/com.foo/recent.bin"
        let systemPath = "/System/Library/CoreServices/SystemVersion.plist"

        fs.setItem(FileEntryMetadata(name: "cache.bin", path: safeCachePath, allocatedSize: 1000, logicalSize: 1000, isDirectory: false, modificationDate: oldTimestamp))
        fs.setItem(FileEntryMetadata(name: "recent.bin", path: recentCachePath, allocatedSize: 2000, logicalSize: 2000, isDirectory: false, modificationDate: Date().timeIntervalSince1970))

        let trash = MockTrashProvider()
        let volume = MockVolumeInfoProvider(tmStatus: TimeMachineStatus(isConfigured: false))
        let manager = CollectorManager(safetyGuard: SafetyGuard(appBundlePath: "/Applications/Reclaim.app"))

        let safeItem = CollectorItem(path: safeCachePath, name: "cache.bin", allocatedSize: 1000, riskLevel: .safe, reason: "App cache")
        let warnItem = CollectorItem(path: recentCachePath, name: "recent.bin", allocatedSize: 2000, riskLevel: .review, reason: "Recent cache")
        let blockedItem = CollectorItem(path: systemPath, name: "SystemVersion.plist", allocatedSize: 500, riskLevel: .advanced, reason: "System")

        await manager.add(contentsOf: [safeItem, safeItem, warnItem, blockedItem])
        let basketCount = await manager.items.count
        XCTAssertEqual(basketCount, 3)

        let permPlan = await manager.dryRun(
            items: [safeItem, warnItem, blockedItem],
            action: .deletePermanently,
            destinationDir: nil,
            fileSystem: fs,
            volumeProvider: volume
        )
        XCTAssertTrue(permPlan.requiresTimeMachineWarning)
        XCTAssertEqual(permPlan.allowedBytes, 1000)
        XCTAssertEqual(permPlan.warningItems.count, 1)
        XCTAssertEqual(permPlan.blockedItems.count, 1)

        let trashPlan = await manager.dryRun(
            items: [safeItem, warnItem, blockedItem],
            action: .moveToTrash,
            destinationDir: nil,
            fileSystem: fs,
            volumeProvider: volume
        )
        XCTAssertFalse(trashPlan.requiresTimeMachineWarning)

        let result = await manager.execute(
            plan: trashPlan,
            destinationDir: nil,
            allowWarnings: false,
            fileSystem: fs,
            trashProvider: trash
        )
        XCTAssertEqual(result.succeededCount, 1)
        XCTAssertEqual(result.failedCount, 2)
        XCTAssertEqual(result.freedBytes, 1000)
        XCTAssertTrue(result.canUndo)
        XCTAssertEqual(trash.trashedPaths, [safeCachePath])

        let undoResult = await manager.undo(result: result, trashProvider: trash)
        XCTAssertEqual(undoResult.restoredCount, 1)
        XCTAssertEqual(undoResult.restoredBytes, 1000)
        XCTAssertEqual(trash.restoredPaths, [safeCachePath])

        let json = try await manager.exportActionLogJSON()
        XCTAssertFalse(json.isEmpty)
        let csv = await manager.exportActionLogCSV()
        XCTAssertTrue(csv.contains("undoMoveToTrash"))
        XCTAssertTrue(csv.contains(safeCachePath))
    }

    func testCollectorManagerMoveArchiveIgnoreAndAllowWarnings() async throws {
        let fs = MockFileSystemProvider(homeDirectoryPath: "/Users/alice")
        let oldTimestamp = Date().addingTimeInterval(-72 * 3600).timeIntervalSince1970
        let fileA = "/Users/alice/Downloads/installer.dmg"
        let fileB = "/Users/alice/Downloads/notes.txt"
        let destDir = "/Volumes/ExternalBackup/Archive"

        fs.setItem(FileEntryMetadata(name: "installer.dmg", path: fileA, allocatedSize: 4000, logicalSize: 4000, isDirectory: false, modificationDate: oldTimestamp))
        fs.setItem(FileEntryMetadata(name: "notes.txt", path: fileB, allocatedSize: 500, logicalSize: 500, isDirectory: false, modificationDate: Date().timeIntervalSince1970))
        fs.setItem(FileEntryMetadata(name: "Archive", path: destDir, allocatedSize: 0, logicalSize: 0, isDirectory: true, modificationDate: oldTimestamp))

        let trash = MockTrashProvider()
        let volume = MockVolumeInfoProvider(tmStatus: TimeMachineStatus(isConfigured: true, lastBackupDate: Date(), daysSinceLastBackup: 1))
        let manager = CollectorManager(safetyGuard: SafetyGuard(appBundlePath: "/Applications/Reclaim.app"))

        let itemA = CollectorItem(path: fileA, name: "installer.dmg", allocatedSize: 4000, riskLevel: .review, reason: "Old DMG")
        let itemB = CollectorItem(path: fileB, name: "notes.txt", allocatedSize: 500, riskLevel: .review, reason: "Recent note")

        // Archive fileA
        let archivePlan = await manager.dryRun(items: [itemA], action: .compressArchive, destinationDir: destDir, fileSystem: fs, volumeProvider: volume)
        XCTAssertEqual(archivePlan.allowedBytes, 4000)
        let archiveRes = await manager.execute(plan: archivePlan, destinationDir: destDir, allowWarnings: false, fileSystem: fs, trashProvider: trash)
        XCTAssertEqual(archiveRes.succeededCount, 1)
        XCTAssertEqual(fs.compressedItems.first?.to, "\(destDir)/installer.dmg.zip")

        // Move fileB with allowWarnings: true (recent file)
        let movePlan = await manager.dryRun(items: [itemB], action: .moveToFolder, destinationDir: destDir, fileSystem: fs, volumeProvider: volume)
        XCTAssertEqual(movePlan.warningItems.count, 1)
        let moveRes = await manager.execute(plan: movePlan, destinationDir: destDir, allowWarnings: true, fileSystem: fs, trashProvider: trash)
        XCTAssertEqual(moveRes.succeededCount, 1)
        XCTAssertEqual(fs.movedItems.first?.to, "\(destDir)/notes.txt")

        // Ignore fileA forever
        let ignorePlan = await manager.dryRun(items: [itemA], action: .ignoreForever, destinationDir: nil, fileSystem: fs, volumeProvider: volume)
        let ignoreRes = await manager.execute(plan: ignorePlan, destinationDir: nil, allowWarnings: false, fileSystem: fs, trashProvider: trash)
        XCTAssertEqual(ignoreRes.succeededCount, 1)
        let isIgnored = await manager.isIgnored(fileA)
        XCTAssertTrue(isIgnored)
    }

    // MARK: - 6.9 AppUpdateChecker

    func testAppUpdateCheckerParsesSparkleAppcastChannelsAndSemVer() async throws {
        let appcastXML = """
        <?xml version="1.0" encoding="utf-8"?>
        <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
          <channel>
            <title>Reclaim Releases</title>
            <item>
              <title>Version 1.0.0</title>
              <pubDate>Mon, 01 Dec 2026 10:00:00 +0000</pubDate>
              <description><![CDATA[Initial release]]></description>
              <enclosure url="https://reclaim.sunnysahsi.com/downloads/Reclaim-1.0.0.zip"
                         sparkle:version="100"
                         sparkle:shortVersionString="1.0.0"
                         type="application/octet-stream" />
            </item>
            <item>
              <title>Version 1.1.0</title>
              <pubDate>Tue, 08 Dec 2026 10:00:00 +0000</pubDate>
              <description><![CDATA[<ul><li>Faster Treemap</li></ul>]]></description>
              <sparkle:version>110</sparkle:version>
              <sparkle:shortVersionString>1.1.0</sparkle:shortVersionString>
              <enclosure url="https://reclaim.sunnysahsi.com/downloads/Reclaim-1.1.0.zip"
                         type="application/octet-stream" />
            </item>
            <item>
              <title>Version 1.2.0-beta.1</title>
              <pubDate>Tue, 15 Dec 2026 10:00:00 +0000</pubDate>
              <description><![CDATA[Preview of signed rule pack updates]]></description>
              <sparkle:channel>beta</sparkle:channel>
              <enclosure url="https://reclaim.sunnysahsi.com/downloads/Reclaim-1.2.0-beta.1.zip"
                         sparkle:version="120"
                         sparkle:shortVersionString="1.2.0-beta.1"
                         type="application/octet-stream" />
            </item>
          </channel>
        </rss>
        """
        let xmlData = Data(appcastXML.utf8)

        // Stable channel excludes beta items and detects newer stable 1.1.0 from 1.0.0
        let stableFrom100 = try AppUpdateChecker.parseAppcastXML(
            xmlData,
            channel: .stable,
            currentVersion: "1.0.0"
        )
        XCTAssertEqual(stableFrom100?.version, "1.1.0")
        XCTAssertEqual(stableFrom100?.buildNumber, 110)
        XCTAssertEqual(stableFrom100?.channel, .stable)
        XCTAssertEqual(stableFrom100?.downloadURL, "https://reclaim.sunnysahsi.com/downloads/Reclaim-1.1.0.zip")
        XCTAssertEqual(stableFrom100?.publishedAt, "Tue, 08 Dec 2026 10:00:00 +0000")
        XCTAssertTrue(stableFrom100?.releaseNotes.contains("Faster Treemap") == true)
        XCTAssertEqual(stableFrom100?.isNewer, true)

        // Stable channel reports isNewer == false when already at 1.1.0 or higher
        let stableFrom110 = try AppUpdateChecker.parseAppcastXML(
            xmlData,
            channel: .stable,
            currentVersion: "1.1.0"
        )
        XCTAssertEqual(stableFrom110?.version, "1.1.0")
        XCTAssertEqual(stableFrom110?.isNewer, false)

        // Beta channel surfaces 1.2.0-beta.1 as newer than 1.1.0
        let betaFrom110 = try AppUpdateChecker.parseAppcastXML(
            xmlData,
            channel: .beta,
            currentVersion: "1.1.0"
        )
        XCTAssertEqual(betaFrom110?.version, "1.2.0-beta.1")
        XCTAssertEqual(betaFrom110?.buildNumber, 120)
        XCTAssertEqual(betaFrom110?.channel, .beta)
        XCTAssertEqual(betaFrom110?.isNewer, true)

        // SemVer pre-release ordering: 1.2.0-beta.1 < 1.2.0
        let betaFrom120 = try AppUpdateChecker.parseAppcastXML(
            xmlData,
            channel: .beta,
            currentVersion: "1.2.0"
        )
        XCTAssertEqual(betaFrom120?.isNewer, false)

        // Async checkForUpdates via injected fetcher
        let checker = AppUpdateChecker { _ in xmlData }
        let fetched = try await checker.checkForUpdates(
            appcastURL: URL(string: "https://reclaim.sunnysahsi.com/appcast.xml")!,
            channel: .beta,
            currentVersion: "1.0.0"
        )
        XCTAssertEqual(fetched?.version, "1.2.0-beta.1")
        XCTAssertEqual(fetched?.isNewer, true)

        // Malformed XML throws invalidXML
        XCTAssertThrowsError(
            try AppUpdateChecker.parseAppcastXML(
                Data("<rss><broken".utf8),
                channel: .stable,
                currentVersion: "1.0.0"
            )
        )
    }

    func testAppUpdateCheckerSelectsBuildMatchingMacOSMinimumSystemVersion() throws {
        let dualAppcastXML = """
        <?xml version="1.0" encoding="utf-8"?>
        <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
          <channel>
            <title>Reclaim Releases</title>
            <item>
              <title>Reclaim v0.2.0 (macOS 26+ Apple Intelligence)</title>
              <sparkle:version>2</sparkle:version>
              <sparkle:shortVersionString>0.2.0</sparkle:shortVersionString>
              <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
              <enclosure url="https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-26.zip" type="application/octet-stream" />
            </item>
            <item>
              <title>Reclaim v0.2.0 (macOS 15+)</title>
              <sparkle:version>2</sparkle:version>
              <sparkle:shortVersionString>0.2.0</sparkle:shortVersionString>
              <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
              <enclosure url="https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-15.zip" type="application/octet-stream" />
            </item>
          </channel>
        </rss>
        """
        let xmlData = Data(dualAppcastXML.utf8)

        let macOS15Pick = try AppUpdateChecker.parseAppcastXML(
            xmlData,
            channel: .stable,
            currentVersion: "0.1.0",
            currentOSVersion: OperatingSystemVersion(majorVersion: 15, minorVersion: 5, patchVersion: 0)
        )
        XCTAssertEqual(macOS15Pick?.minimumSystemVersion, "15.0")
        XCTAssertEqual(macOS15Pick?.downloadURL, "https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-15.zip")
        XCTAssertEqual(macOS15Pick?.isNewer, true)

        let macOS26Pick = try AppUpdateChecker.parseAppcastXML(
            xmlData,
            channel: .stable,
            currentVersion: "0.1.0",
            currentOSVersion: OperatingSystemVersion(majorVersion: 26, minorVersion: 1, patchVersion: 0)
        )
        XCTAssertEqual(macOS26Pick?.minimumSystemVersion, "26.0")
        XCTAssertEqual(macOS26Pick?.downloadURL, "https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-26.zip")
        XCTAssertEqual(macOS26Pick?.isNewer, true)
    }
}
