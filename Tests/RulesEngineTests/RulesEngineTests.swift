import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
import Testing
@testable import PlatformAbstraction
@testable import ScannerCore
@testable import RulesEngine

private struct MockFileSystemProvider: FileSystemProvider {
    let homeDirectoryPath: String
    let installedBundleIDs: Set<String>
    let installedAppNames: Set<String>
    let existingPaths: Set<String>

    init(
        homeDirectoryPath: String = "/Users/tester",
        installedBundleIDs: Set<String> = [],
        installedAppNames: Set<String> = [],
        existingPaths: Set<String> = []
    ) {
        self.homeDirectoryPath = homeDirectoryPath
        self.installedBundleIDs = Set(installedBundleIDs.map { $0.lowercased() })
        self.installedAppNames = Set(installedAppNames.map { $0.lowercased() })
        self.existingPaths = existingPaths
    }

    func listDirectory(at path: String) throws -> DirectoryListing {
        DirectoryListing(entries: [])
    }

    func statItem(at path: String) throws -> FileEntryMetadata {
        throw PlatformError.itemNotFound(path: path)
    }

    func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool { false }
    func isFileInUse(at path: String) -> Bool { false }
    func ownerAppName(for path: String) -> String? { nil }

    func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool {
        if let bundleID = bundleIdentifier?.lowercased(), installedBundleIDs.contains(bundleID) {
            return true
        }
        if let name = appName?.lowercased(), installedAppNames.contains(name) {
            return true
        }
        return false
    }

    func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data { Data() }
    func moveItem(from sourcePath: String, to destinationPath: String) throws {}
    func compressItem(at sourcePath: String, to archivePath: String) throws {}
    func exists(at path: String) -> Bool { existingPaths.contains(path) }
}

private final class TreeBuilder {
    private var nodes: [ScanNode] = []
    private var lastChild: [NodeID] = []
    private var pool = StringPool()

    init(rootPath: String, rootName: String = "tester") {
        let nameID = pool.intern(rootName)
        nodes.append(
            ScanNode(
                nameID: nameID,
                parent: invalidNodeID,
                firstChild: invalidNodeID,
                nextSibling: invalidNodeID,
                flags: [.isDirectory],
                kind: .folder,
                depth: 0
            )
        )
        lastChild.append(invalidNodeID)
    }

    @discardableResult
    func addDir(
        _ name: String,
        parent: NodeID,
        isPackage: Bool = false,
        modDate: Date = Date()
    ) -> NodeID {
        let nameID = pool.intern(name)
        var flags: NodeFlags = [.isDirectory]
        if isPackage { flags.insert(.isPackage) }
        let depth = (nodes[Int(parent)].depth) + 1
        let id = NodeID(nodes.count)
        nodes.append(
            ScanNode(
                nameID: nameID,
                parent: parent,
                firstChild: invalidNodeID,
                nextSibling: invalidNodeID,
                allocatedSize: 0,
                logicalSize: 0,
                itemCount: 0,
                modificationTime: ScanTree.clampedTimestamp(modDate.timeIntervalSince1970),
                lastAccessTime: ScanTree.clampedTimestamp(modDate.timeIntervalSince1970),
                flags: flags,
                kind: FileKind.infer(name: name, isDirectory: true, isPackage: isPackage),
                depth: depth
            )
        )
        lastChild.append(invalidNodeID)
        link(child: id, to: parent)
        return id
    }

    @discardableResult
    func addFile(
        _ name: String,
        parent: NodeID,
        size: UInt64,
        modDate: Date = Date(),
        accessDate: Date? = nil
    ) -> NodeID {
        let nameID = pool.intern(name)
        let depth = (nodes[Int(parent)].depth) + 1
        let id = NodeID(nodes.count)
        let access = accessDate ?? modDate
        nodes.append(
            ScanNode(
                nameID: nameID,
                parent: parent,
                firstChild: invalidNodeID,
                nextSibling: invalidNodeID,
                allocatedSize: size,
                logicalSize: size,
                itemCount: 1,
                modificationTime: ScanTree.clampedTimestamp(modDate.timeIntervalSince1970),
                lastAccessTime: ScanTree.clampedTimestamp(access.timeIntervalSince1970),
                flags: [],
                kind: FileKind.infer(name: name, isDirectory: false, isPackage: false),
                depth: depth
            )
        )
        lastChild.append(invalidNodeID)
        link(child: id, to: parent)
        return id
    }

    private func link(child: NodeID, to parent: NodeID) {
        let pIdx = Int(parent)
        if nodes[pIdx].firstChild == invalidNodeID {
            nodes[pIdx].firstChild = child
        } else {
            let tailIdx = Int(lastChild[pIdx])
            nodes[tailIdx].nextSibling = child
        }
        lastChild[pIdx] = child
    }

    func build(rootPath: String, scannedAt: Date = Date()) -> ScanTree {
        var aggregated = nodes
        if aggregated.count > 1 {
            for idx in stride(from: aggregated.count - 1, through: 1, by: -1) {
                let child = aggregated[idx]
                let pIdx = Int(child.parent)
                aggregated[pIdx].allocatedSize &+= child.allocatedSize
                aggregated[pIdx].logicalSize &+= child.logicalSize
                aggregated[pIdx].itemCount &+= max(1, child.itemCount)
            }
        }
        return ScanTree(
            rootID: 0,
            rootPath: rootPath,
            nodes: aggregated,
            stringPool: pool,
            scannedAt: scannedAt
        )
    }
}

@Suite("RulesEngine Tests")
struct RulesEngineTests {
    @Test("RiskLevel ordering and metadata")
    func riskLevelOrdering() {
        #expect(RiskLevel.safe < RiskLevel.review)
        #expect(RiskLevel.review < RiskLevel.advanced)
        #expect(RiskLevel.safe.badgeSymbol == "🟢")
        #expect(RiskLevel.review.badgeSymbol == "🟡")
        #expect(RiskLevel.advanced.badgeSymbol == "🔴")
    }

    @Test("Bundled rule pack loads and validates all Appendix A categories")
    func bundledRulePackLoads() throws {
        let pack = try RulePackLoader.loadBundledRulePack()
        #expect(!pack.version.isEmpty)
        #expect(pack.rules.count >= 18)

        let ids = Set(pack.rules.map(\.id))
        let requiredIDs = [
            "user-app-caches",
            "user-logs-old",
            "user-trash",
            "xcode-derived-data",
            "xcode-archives",
            "ios-device-support",
            "ios-simulators",
            "node-modules-inactive",
            "package-manager-caches",
            "homebrew-cache",
            "jvm-rust-package-caches",
            "python-caches",
            "python-venvs",
            "docker-desktop-data",
            "ios-device-backups",
            "downloads-installers",
            "mail-downloads",
            "app-leftovers",
            "protected-libraries"
        ]
        for requiredID in requiredIDs {
            #expect(ids.contains(requiredID), "Missing rule \(requiredID)")
        }

        let dockerRule = pack.rules.first { $0.id == "docker-desktop-data" }
        #expect(dockerRule?.riskLevel == .advanced)
        #expect(dockerRule?.enabledByDefault == false)
        #expect(dockerRule?.ownerCommand == "docker system prune")

        let protectedRule = pack.rules.first { $0.id == "protected-libraries" }
        #expect(protectedRule?.riskLevel == .advanced)
        #expect(protectedRule?.recommendedAction == .revealAndOpenApp)
        #expect(protectedRule?.enabledByDefault == false)
    }

    @Test("RulePackLoader rejects invalid rule packs")
    func rulePackValidationErrors() {
        let badJSON = """
        {
          "version": "1.0",
          "updatedAt": "2026-12-01T00:00:00Z",
          "rules": [
            {
              "id": "dup",
              "title": "One",
              "category": "Test",
              "riskLevel": "advanced",
              "explanation": "x",
              "regenerationInfo": "y",
              "recommendedAction": "moveToTrash",
              "matcher": { "pathGlobs": ["a/*"] },
              "enabledByDefault": true
            }
          ]
        }
        """.data(using: .utf8)!

        #expect(throws: RulePackLoaderError.self) {
            _ = try RulePackLoader.loadRulePack(from: badJSON)
        }
    }

    @Test("RuleEvaluator evaluates caches, logs, node_modules, app leftovers, and protected libraries")
    func ruleEvaluatorEndToEnd() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let oldDate = now.addingTimeInterval(-45 * 86_400)
        let recentDate = now.addingTimeInterval(-5 * 86_400)
        let home = "/Users/tester"

        let builder = TreeBuilder(rootPath: home, rootName: "tester")
        let library = builder.addDir("Library", parent: 0)
        let caches = builder.addDir("Caches", parent: library)
        let spotifyCache = builder.addDir("com.spotify.client", parent: caches)
        builder.addFile("cache.db", parent: spotifyCache, size: 500_000)
        let homebrewCache = builder.addDir("Homebrew", parent: caches)
        builder.addFile("bottle.tar.gz", parent: homebrewCache, size: 300_000)

        let logs = builder.addDir("Logs", parent: library)
        builder.addFile("old.log", parent: logs, size: 200_000, modDate: oldDate)
        builder.addFile("recent.log", parent: logs, size: 100_000, modDate: recentDate)

        let trash = builder.addDir(".Trash", parent: 0)
        builder.addFile("deleted.zip", parent: trash, size: 400_000)

        let downloads = builder.addDir("Downloads", parent: 0)
        builder.addFile("AppInstaller.dmg", parent: downloads, size: 900_000)
        builder.addFile("notes.pdf", parent: downloads, size: 100_000)

        // Inactive node_modules with package.json
        let projects = builder.addDir("Projects", parent: 0)
        let oldProj = builder.addDir("old-web", parent: projects, modDate: oldDate)
        builder.addFile("package.json", parent: oldProj, size: 1_000, modDate: oldDate)
        let oldNM = builder.addDir("node_modules", parent: oldProj, modDate: oldDate)
        builder.addFile("bundle.js", parent: oldNM, size: 2_000_000, modDate: oldDate)

        // Active node_modules (< 30 days)
        let activeProj = builder.addDir("active-web", parent: projects, modDate: recentDate)
        builder.addFile("package.json", parent: activeProj, size: 1_000, modDate: recentDate)
        let activeNM = builder.addDir("node_modules", parent: activeProj, modDate: oldDate)
        builder.addFile("bundle.js", parent: activeNM, size: 3_000_000, modDate: oldDate)

        // App leftovers: one uninstalled, one installed
        let appSupport = builder.addDir("Application Support", parent: library)
        let uninstalledAppDir = builder.addDir("OldRemovedApp", parent: appSupport)
        builder.addFile("data.sqlite", parent: uninstalledAppDir, size: 700_000)
        let installedAppDir = builder.addDir("Slack", parent: appSupport)
        builder.addFile("cache.dat", parent: installedAppDir, size: 800_000)

        // Protected library
        let pictures = builder.addDir("Pictures", parent: 0)
        let photosLib = builder.addDir("Photos Library.photoslibrary", parent: pictures, isPackage: true)
        builder.addFile("database.sqlite", parent: photosLib, size: 10_000_000)

        let tree = builder.build(rootPath: home, scannedAt: now)
        let fs = MockFileSystemProvider(
            homeDirectoryPath: home,
            installedAppNames: ["Slack"]
        )
        let pack = RulePackLoader.defaultBuiltInPack()
        let evaluator = RuleEvaluator(rulePack: pack, fileSystem: fs)

        let result = evaluator.evaluate(tree: tree, referenceDate: now)

        let byID = Dictionary(uniqueKeysWithValues: result.suggestions.map { ($0.id, $0) })

        // User app cache (500_000) preselected, Homebrew separate
        #expect(byID["user-app-caches"]?.totalReclaimableBytes == 500_000)
        #expect(byID["user-app-caches"]?.isPreselected == true)

        #expect(byID["homebrew-cache"]?.totalReclaimableBytes == 300_000)
        #expect(byID["homebrew-cache"]?.canDeleteDirectly == false)
        #expect(byID["homebrew-cache"]?.isPreselected == false)

        // Old logs only (> 30 days)
        #expect(byID["user-logs-old"]?.totalReclaimableBytes == 200_000)
        #expect(byID["user-logs-old"]?.isPreselected == true)

        // Trash
        #expect(byID["user-trash"]?.totalReclaimableBytes == 400_000)
        #expect(byID["user-trash"]?.isPreselected == true)

        // Downloads installer only
        #expect(byID["downloads-installers"]?.totalReclaimableBytes == 900_000)
        #expect(byID["downloads-installers"]?.isPreselected == false)

        // Inactive node_modules only
        #expect(byID["node-modules-inactive"]?.items.count == 1)
        #expect(byID["node-modules-inactive"]?.totalReclaimableBytes == 2_000_000)
        #expect(byID["node-modules-inactive"]?.items.first?.note?.contains("45 days ago") == true)

        // App leftovers: only OldRemovedApp, never preselected
        #expect(byID["app-leftovers"]?.items.map(\.name) == ["OldRemovedApp"])
        #expect(byID["app-leftovers"]?.isPreselected == false)

        // Protected library: advanced, read-only
        #expect(byID["protected-libraries"]?.totalReclaimableBytes == 10_000_000)
        #expect(byID["protected-libraries"]?.canDeleteDirectly == false)
        #expect(byID["protected-libraries"]?.isPreselected == false)

        // Ranking: safe first, then review, then advanced
        let risks = result.suggestions.map(\.rule.riskLevel)
        #expect(risks == risks.sorted())

        // explainPath on nested node inside DerivedData or Photos Library
        let explainedPhotos = evaluator.explainPath("\(home)/Pictures/Photos Library.photoslibrary/database.sqlite", in: tree)
        #expect(explainedPhotos?.id == "protected-libraries")

        // Ignored path & ignored rule
        let filtered = evaluator.evaluate(
            tree: tree,
            ignoredRuleIDs: ["user-trash"],
            ignoredPaths: ["\(home)/Library/Caches/com.spotify.client"],
            referenceDate: now
        )
        let filteredIDs = Set(filtered.suggestions.map(\.id))
        #expect(!filteredIDs.contains("user-trash"))
        #expect(!filteredIDs.contains("user-app-caches"))
    }

    @Test("SystemDataExplainer produces non-overlapping plain-language buckets")
    func systemDataExplainerNoDoubleCount() {
        let home = "/Users/tester"
        let builder = TreeBuilder(rootPath: home, rootName: "tester")
        let library = builder.addDir("Library", parent: 0)
        let caches = builder.addDir("Caches", parent: library)
        let safariCache = builder.addDir("com.apple.Safari", parent: caches)
        builder.addFile("cache.bin", parent: safariCache, size: 1_000)
        let brewCache = builder.addDir("Homebrew", parent: caches)
        builder.addFile("brew.tar", parent: brewCache, size: 2_000)

        let dev = builder.addDir("Developer", parent: library)
        let derived = builder.addDir("DerivedData", parent: dev)
        builder.addFile("build.o", parent: derived, size: 4_000)

        let appSupport = builder.addDir("Application Support", parent: library)
        let mobileSync = builder.addDir("MobileSync", parent: appSupport)
        let backup = builder.addDir("Backup", parent: mobileSync)
        builder.addFile("iphone.bak", parent: backup, size: 8_000)

        let tree = builder.build(rootPath: home)
        let volume = VolumeInfo(
            name: "Macintosh HD",
            mountPath: "/",
            totalBytes: 500_000_000_000,
            availableBytes: 100_000_000_000,
            importantAvailableBytes: 120_000_000_000
        )
        let snapshots = [LocalSnapshotInfo(name: "com.apple.TimeMachine.2026-12-01-000000")]

        let explainer = SystemDataExplainer()
        let breakdown = explainer.explain(
            tree: tree,
            homePath: home,
            volumeInfo: volume,
            snapshots: snapshots
        )

        let bucketMap = Dictionary(uniqueKeysWithValues: breakdown.buckets.map { ($0.id, $0) })
        // Homebrew (2_000) was attributed to Developer (2_000 + 4_000 = 6_000), NOT double-counted in Caches (1_000)
        #expect(bucketMap["caches-and-temp"]?.allocatedBytes == 1_000)
        #expect(bucketMap["xcode-and-developer"]?.allocatedBytes == 6_000)
        #expect(bucketMap["ios-backups"]?.allocatedBytes == 8_000)
        #expect(bucketMap["purgeable-space"]?.allocatedBytes == 20_000_000_000)
        #expect(breakdown.snapshotCount == 1)
        #expect(breakdown.totalObservedBytes == 15_000)
    }

    // MARK: - CR-7 Signed & Updatable Rule Packs

    @Test("RulePackSignatureVerifier verifies canonical payloads and bundled default_rules.json")
    func rulePackSignatureVerification() throws {
        let bundled = try RulePackLoader.loadBundledRulePack()
        let unsigned = RulePack(
            version: bundled.version,
            updatedAt: bundled.updatedAt,
            signature: nil,
            rules: bundled.rules
        )

        // Canonical payload must exclude the signature field itself.
        let payloadWithSig = try RulePackSignatureVerifier.canonicalPayload(for: bundled)
        let payloadWithoutSig = try RulePackSignatureVerifier.canonicalPayload(for: unsigned)
        #expect(payloadWithSig == payloadWithoutSig)

        let mockProvider = TestSignatureProvider { sig, pub, msg in
            sig == "valid-sig" && pub == "pub-1" && msg == payloadWithoutSig
        }
        #expect(RulePackSignatureVerifier.verify(unsigned, using: mockProvider, publicKeyBase64: "pub-1") == .unsigned)

        let validMockPack = RulePack(
            version: bundled.version,
            updatedAt: bundled.updatedAt,
            signature: "valid-sig",
            rules: bundled.rules
        )
        #expect(RulePackSignatureVerifier.verify(validMockPack, using: mockProvider, publicKeyBase64: "pub-1") == .verified)

        let badMockPack = RulePack(
            version: bundled.version,
            updatedAt: bundled.updatedAt,
            signature: "wrong-sig",
            rules: bundled.rules
        )
        #expect(RulePackSignatureVerifier.verify(badMockPack, using: mockProvider, publicKeyBase64: "pub-1") == .invalidSignature)

        #if canImport(CryptoKit)
        // Verify the real bundled default_rules.json Ed25519 signature against defaultPublicKeyBase64.
        let cryptoProvider = CryptoKitTestSignatureProvider()
        #expect(RulePackSignatureVerifier.verify(bundled, using: cryptoProvider) == .verified)

        // Tampering with version or rules invalidates the bundled signature.
        let tampered = RulePack(
            version: "9.9.9",
            updatedAt: bundled.updatedAt,
            signature: bundled.signature,
            rules: bundled.rules
        )
        #expect(RulePackSignatureVerifier.verify(tampered, using: cryptoProvider) == .invalidSignature)
        #endif
    }

    @Test("RulePackUpdater imports valid signed packs, rejects invalid signatures, and respects SemVer")
    func rulePackUpdaterImportAndPersistence() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("reclaim-rule-updater-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let storageURL = tempDir.appendingPathComponent("rules.json")

        let basePack = RulePack(
            version: "1.0.0",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            signature: "base-sig",
            rules: [
                CleanupRule(
                    id: "rule-a",
                    title: "Rule A",
                    category: "Caches",
                    riskLevel: .safe,
                    explanation: "Test",
                    regenerationInfo: "Rebuilt",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(pathGlobs: ["Library/Caches/*"])
                )
            ]
        )

        #if canImport(CryptoKit)
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
        let signatureProvider = CryptoKitTestSignatureProvider()

        let signedV110 = try makeSignedPackJSON(
            version: "1.1.0",
            rules: basePack.rules,
            privateKey: privateKey
        )
        let signedV090 = try makeSignedPackJSON(
            version: "0.9.0",
            rules: basePack.rules,
            privateKey: privateKey
        )
        let unsignedV120 = try makeUnsignedPackJSON(
            version: "1.2.0",
            rules: basePack.rules
        )
        let tamperedV130 = try makeTamperedPackJSON(
            version: "1.3.0",
            rules: basePack.rules,
            privateKey: privateKey
        )
        #else
        let publicKeyBase64 = "test-pub"
        let signatureProvider = TestSignatureProvider { sig, _, _ in sig == "good-sig" }
        let signedV110 = try makeMockPackJSON(version: "1.1.0", signature: "good-sig", rules: basePack.rules)
        let signedV090 = try makeMockPackJSON(version: "0.9.0", signature: "good-sig", rules: basePack.rules)
        let unsignedV120 = try makeMockPackJSON(version: "1.2.0", signature: nil, rules: basePack.rules)
        let tamperedV130 = try makeMockPackJSON(version: "1.3.0", signature: "bad-sig", rules: basePack.rules)
        #endif

        let updater = RulePackUpdater(
            storageURL: storageURL,
            publicKeyBase64: publicKeyBase64,
            bundledPackProvider: { basePack },
            dataFetcher: { _ in signedV110 }
        )

        // Initially loads bundled 1.0.0
        let initial = await updater.loadActiveRulePack(signatureProvider: signatureProvider)
        #expect(initial.pack.version == "1.0.0")

        // Rejects unsigned and invalid-signature packs when requireValidSignature == true
        await #expect(throws: RulePackUpdateError.signatureVerificationFailed(.unsigned)) {
            _ = try await updater.importRulePack(data: unsignedV120, signatureProvider: signatureProvider)
        }
        await #expect(throws: RulePackUpdateError.signatureVerificationFailed(.invalidSignature)) {
            _ = try await updater.importRulePack(data: tamperedV130, signatureProvider: signatureProvider)
        }

        // Rejects downgrade without persisting
        let downgrade = try await updater.importRulePack(data: signedV090, signatureProvider: signatureProvider)
        #expect(downgrade.wasUpdated == false)
        #expect(downgrade.pack.version == "1.0.0")

        // Fetches & persists v1.1.0
        let remoteURL = URL(string: "https://reclaim.sunnysahsi.com/rules/latest.json")!
        let updated = try await updater.fetchRulePack(from: remoteURL, signatureProvider: signatureProvider)
        #expect(updated.wasUpdated == true)
        #expect(updated.signatureStatus == .verified)
        #expect(updated.pack.version == "1.1.0")
        #expect(FileManager.default.fileExists(atPath: storageURL.path))

        // Reloading from a fresh RulePackUpdater picks up persisted v1.1.0
        let reloadedUpdater = RulePackUpdater(
            storageURL: storageURL,
            publicKeyBase64: publicKeyBase64,
            bundledPackProvider: { basePack }
        )
        let active = await reloadedUpdater.loadActiveRulePack(signatureProvider: signatureProvider)
        #expect(active.pack.version == "1.1.0")
        #expect(active.status == .verified)
    }

    // MARK: - CR-8 Local Path Explainer

    @Test("LocalPathExplainer combines rule catalog, on-device AI, and local knowledge base")
    func localPathExplainerCoversKnowledgeBaseAndProviders() async throws {
        let explainer = LocalPathExplainer()
        let bundled = try RulePackLoader.loadBundledRulePack()
        let derivedRule = bundled.rules.first { $0.id == "xcode-derived-data" }

        // 1. On-device AI takes precedence when available and non-empty
        let aiProvider = MockOnDeviceAIExplainer(
            isAvailable: true,
            response: "Xcode's temporary build cache for MyApp. Safe to clear anytime."
        )
        let aiResult = await explainer.explain(
            path: "/Users/tester/Library/Developer/Xcode/DerivedData/MyApp-abc",
            itemName: "MyApp-abc",
            allocatedSizeBytes: 2_000_000_000,
            isDirectory: true,
            matchedRule: derivedRule,
            ownerApp: "Xcode",
            aiProvider: aiProvider
        )
        #expect(aiResult.source == .onDeviceAI)
        #expect(aiResult.summary.contains("MyApp"))
        #expect(aiResult.ownerHint == "Xcode")

        // 2. Falls back to matchedRule when AI returns nil
        let nilAI = MockOnDeviceAIExplainer(isAvailable: true, response: nil)
        let ruleResult = await explainer.explain(
            path: "/Users/tester/Library/Developer/Xcode/DerivedData/MyApp-abc",
            itemName: "MyApp-abc",
            allocatedSizeBytes: 2_000_000_000,
            isDirectory: true,
            matchedRule: derivedRule,
            ownerApp: nil,
            aiProvider: nilAI
        )
        #expect(ruleResult.source == .ruleCatalog)
        #expect(ruleResult.title == "Xcode DerivedData")

        // 3. Built-in local knowledge base handles unfamiliar macOS & developer paths without AI or matchedRule
        let knowledgeSamples: [(path: String, name: String, isDir: Bool, expectedKeyword: String)] = [
            ("/Users/tester/Library/Developer/CoreSimulator", "CoreSimulator", true, "simulator"),
            ("/Users/tester/Library/Application Support/MobileSync/Backup", "Backup", true, "backup"),
            ("/Users/tester/Library/Containers/com.example.App", "com.example.App", true, "sandbox"),
            ("/Users/tester/Library/Group Containers/group.com.example.suite", "group.com.example.suite", true, "shared"),
            ("/Users/tester/Library/Caches/com.example.browser", "com.example.browser", true, "cache"),
            ("/Users/tester/Library/Logs/DiagnosticReports", "DiagnosticReports", true, "log"),
            ("/Users/tester/Library/Saved Application State/com.example.savedState", "com.example.savedState", true, "window"),
            ("/Users/tester/Projects/web/node_modules", "node_modules", true, "JavaScript"),
            ("/Users/tester/Projects/web/.git", ".git", true, "Git"),
            ("/Users/tester/Projects/ml/.venv", ".venv", true, "Python"),
            ("/Users/tester/Library/Mail/V10", "V10", true, "Mail"),
            ("/Users/tester/Library/Messages/Attachments", "Attachments", true, "iMessage"),
            ("/Users/tester/.Trash/old-archive", "old-archive", true, "Trash"),
            ("/Applications/Slack.app", "Slack.app", true, "application"),
            ("/Library/Application Support/Vendor", "Vendor", true, "System-Wide Library"),
            ("/System/Library/CoreServices", "CoreServices", true, "SIP"),
            ("/Users/tester/Downloads/Installer.dmg", "Installer.dmg", false, "installer"),
            ("/Users/tester/Downloads/notes.pdf", "notes.pdf", false, "Downloads")
        ]

        for sample in knowledgeSamples {
            let result = await explainer.explain(
                path: sample.path,
                itemName: sample.name,
                allocatedSizeBytes: 1024,
                isDirectory: sample.isDir,
                matchedRule: nil,
                ownerApp: nil,
                aiProvider: nil
            )
            #expect(result.source == .localKnowledgeBase)
            let combined = "\(result.title) \(result.summary) \(result.safetyNote)".lowercased()
            #expect(combined.contains(sample.expectedKeyword.lowercased()), "Missing '\(sample.expectedKeyword)' for \(sample.path)")
        }
    }
}

// MARK: - Test Helpers for CR-7 & CR-8

private struct TestSignatureProvider: SignatureProvider {
    let verifier: @Sendable (String, String, Data) -> Bool

    func verifyEd25519(signatureBase64: String, publicKeyBase64: String, message: Data) -> Bool {
        verifier(signatureBase64, publicKeyBase64, message)
    }
}

private struct MockOnDeviceAIExplainer: OnDeviceAIExplainerProvider {
    let isAvailable: Bool
    let response: String?

    func explainPath(
        _ path: String,
        itemName: String,
        allocatedSizeBytes: UInt64,
        isDirectory: Bool
    ) async -> String? {
        response
    }
}

#if canImport(CryptoKit)
private struct CryptoKitTestSignatureProvider: SignatureProvider {
    func verifyEd25519(signatureBase64: String, publicKeyBase64: String, message: Data) -> Bool {
        guard let sigData = Data(base64Encoded: signatureBase64),
              let pubData = Data(base64Encoded: publicKeyBase64),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData) else {
            return false
        }
        return publicKey.isValidSignature(sigData, for: message)
    }
}

private func makeSignedPackJSON(
    version: String,
    rules: [CleanupRule],
    privateKey: Curve25519.Signing.PrivateKey
) throws -> Data {
    let updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
    let unsigned = RulePack(version: version, updatedAt: updatedAt, signature: nil, rules: rules)
    let payload = try RulePackSignatureVerifier.canonicalPayload(for: unsigned)
    let sig = try privateKey.signature(for: payload).base64EncodedString()
    let signed = RulePack(version: version, updatedAt: updatedAt, signature: sig, rules: rules)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(signed)
}

private func makeUnsignedPackJSON(version: String, rules: [CleanupRule]) throws -> Data {
    let pack = RulePack(version: version, updatedAt: Date(timeIntervalSince1970: 1_800_000_000), signature: nil, rules: rules)
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(pack)
}

private func makeTamperedPackJSON(
    version: String,
    rules: [CleanupRule],
    privateKey: Curve25519.Signing.PrivateKey
) throws -> Data {
    let updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
    let original = RulePack(version: "1.0.1", updatedAt: updatedAt, signature: nil, rules: rules)
    let payload = try RulePackSignatureVerifier.canonicalPayload(for: original)
    let sig = try privateKey.signature(for: payload).base64EncodedString()
    // Signed for 1.0.1, but tampered version to `version`
    let tampered = RulePack(version: version, updatedAt: updatedAt, signature: sig, rules: rules)
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(tampered)
}
#else
private func makeMockPackJSON(version: String, signature: String?, rules: [CleanupRule]) throws -> Data {
    let pack = RulePack(version: version, updatedAt: Date(timeIntervalSince1970: 1_800_000_000), signature: signature, rules: rules)
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(pack)
}
#endif
