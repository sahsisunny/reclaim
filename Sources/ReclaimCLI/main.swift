import Darwin
import Foundation
import PlatformAbstraction
import RulesEngine
import ScannerCore
import ReclaimPlatformMacOS

struct ReclaimCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let subcommand = args.first else {
            printUsage()
            Darwin.exit(1)
        }

        switch subcommand {
        case "-h", "--help", "help":
            printUsage()
            return
        case "scan":
            guard args.count >= 2 else {
                fputs("error: missing <path> for 'scan'\n", stderr)
                printUsage()
                Darwin.exit(1)
            }
            let exitCode = await runScan(rawPath: args[1], extraArgs: Array(args.dropFirst(2)))
            if exitCode != 0 { Darwin.exit(exitCode) }
        case "volumes":
            let exitCode = await runVolumes()
            if exitCode != 0 { Darwin.exit(exitCode) }
        case "rules":
            guard args.count >= 2 else {
                fputs("error: missing <path> for 'rules'\n", stderr)
                printUsage()
                Darwin.exit(1)
            }
            let exitCode = await runRules(rawPath: args[1])
            if exitCode != 0 { Darwin.exit(exitCode) }
        case "synthetic":
            guard args.count >= 2, let count = Int(args[1]), count >= 1 else {
                fputs("error: 'synthetic' requires a positive integer <count>\n", stderr)
                printUsage()
                Darwin.exit(1)
            }
            let exitCode = await runSynthetic(nodeCount: count)
            if exitCode != 0 { Darwin.exit(exitCode) }
        default:
            fputs("error: unknown subcommand '\(subcommand)'\n", stderr)
            printUsage()
            Darwin.exit(1)
        }
    }

    // MARK: - Subcommands

    private static func runScan(rawPath: String, extraArgs: [String]) async -> Int32 {
        let targetPath = resolvePath(rawPath)
        var skipOtherMounts = true
        var expandPackages = true
        for arg in extraArgs {
            if arg == "--include-mounts" {
                skipOtherMounts = false
            } else if arg == "--collapse-packages" {
                expandPackages = false
            }
        }

        let fileSystem = MacOSFileSystemProvider()
        let scanner = DiskScanner(fileSystem: fileSystem)
        let config = ScanConfiguration(
            rootPath: targetPath,
            skipOtherMounts: skipOtherMounts,
            expandPackages: expandPackages
        )

        let rssBefore = currentResidentMemoryBytes()
        let start = ContinuousClock.now

        do {
            let tree = try await scanner.scan(configuration: config)
            let elapsed = durationSeconds(since: start)
            let rssAfter = currentResidentMemoryBytes()

            let counts = countFilesAndDirectories(in: tree)
            let filesPerSec = elapsed > 0 ? Double(counts.files) / elapsed : 0
            let nodesPerSec = elapsed > 0 ? Double(tree.nodeCount) / elapsed : 0

            print("=== Reclaim Scan Benchmark ===")
            print("Path:            \(tree.rootPath)")
            print("Files:           \(counts.files)")
            print("Directories:     \(counts.directories)")
            print("Total Nodes:     \(tree.nodeCount)")
            print("Allocated Size:  \(formatBytes(tree.totalAllocatedSize)) (\(tree.totalAllocatedSize) bytes)")
            print("Logical Size:    \(formatBytes(tree.totalLogicalSize)) (\(tree.totalLogicalSize) bytes)")
            print(String(format: "Elapsed:         %.4f s", elapsed))
            print(String(format: "Throughput:      %.0f files/s (%.0f nodes/s)", filesPerSec, nodesPerSec))
            print(String(format: "RSS Memory:      %.2f MB (delta: %+.2f MB)", bytesToMB(rssAfter), bytesToMB(rssAfter) - bytesToMB(rssBefore)))
            print("Unreadable:      \(tree.unreadableAreas.count)")

            if !tree.unreadableAreas.isEmpty {
                for area in tree.unreadableAreas.prefix(10) {
                    print("  [unreadable] \(area.path) — \(area.reason)")
                }
                if tree.unreadableAreas.count > 10 {
                    print("  ... and \(tree.unreadableAreas.count - 10) more unreadable areas")
                }
            }

            let topChildren = ScanQueryEngine.sortedChildren(
                of: tree.rootID,
                in: tree,
                sortBy: .allocatedSize,
                ascending: false
            ).prefix(10)

            print("\nTop 10 Largest Children:")
            if topChildren.isEmpty {
                print("  (none)")
            } else {
                for (idx, childID) in topChildren.enumerated() {
                    guard let node = tree.node(id: childID) else { continue }
                    let name = tree.name(of: childID)
                    let kindLabel = node.isDirectory ? (node.isPackage ? "pkg" : "dir") : "file"
                    print(String(
                        format: "  %2d. %-10@  [%4@]  %6u items  %@",
                        idx + 1,
                        formatBytes(node.allocatedSize) as NSString,
                        kindLabel as NSString,
                        node.itemCount,
                        name
                    ))
                }
            }
            return 0
        } catch {
            fputs("scan failed for '\(targetPath)': \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    private static func runVolumes() async -> Int32 {
        let volumeProvider = MacOSVolumeInfoProvider()
        let permissionsProvider = MacOSPermissionsProvider()

        do {
            let volumes = try volumeProvider.listVolumes()
            let tmStatus = await volumeProvider.timeMachineStatus()
            let fdaStatus = permissionsProvider.fullDiskAccessStatus()

            print("=== Mounted Volumes ===")
            if volumes.isEmpty {
                print("  (no volumes reported)")
            } else {
                for vol in volumes {
                    let startupBadge = vol.isStartupVolume ? " [Startup]" : ""
                    let roBadge = vol.isReadOnly ? " [Read-Only]" : ""
                    let locationBadge = vol.isInternal ? "Internal" : "External"
                    print("\(vol.name) (\(vol.mountPath))\(startupBadge)\(roBadge)")
                    print("  Type:        \(vol.fileSystemType) (\(locationBadge))")
                    print("  Total:       \(formatBytes(vol.totalBytes))")
                    print("  Used:        \(formatBytes(vol.usedBytes))")
                    print("  Available:   \(formatBytes(vol.availableBytes)) (Important: \(formatBytes(vol.importantAvailableBytes)))")
                    print("  Purgeable:   \(formatBytes(vol.purgeableBytes))")
                }
            }

            print("\n=== Time Machine Status ===")
            print("Configured:      \(tmStatus.isConfigured ? "Yes" : "No")")
            if let lastBackup = tmStatus.lastBackupDate {
                let days = tmStatus.daysSinceLastBackup ?? 0
                print("Last Backup:     \(lastBackup.formatted(.iso8601)) (\(days) day(s) ago)")
            } else {
                print("Last Backup:     Unknown / None")
            }
            print("Recent (<=14d):  \(tmStatus.hasRecentBackup ? "Yes" : "No")")

            if let snapshots = try? await volumeProvider.listLocalSnapshots(for: "/") {
                print("Local Snapshots: \(snapshots.count)")
                for snap in snapshots.prefix(10) {
                    print("  - \(snap.name)")
                }
            }

            print("\n=== Permissions ===")
            print("Full Disk Access: \(fdaStatus.rawValue)")
            return 0
        } catch {
            fputs("volumes check failed: \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    private static func runRules(rawPath: String) async -> Int32 {
        let targetPath = resolvePath(rawPath)
        let fileSystem = MacOSFileSystemProvider()
        let volumeProvider = MacOSVolumeInfoProvider()
        let scanner = DiskScanner(fileSystem: fileSystem)

        do {
            let tree = try await scanner.scan(configuration: ScanConfiguration(rootPath: targetPath))
            let evaluator = RuleEvaluator(fileSystem: fileSystem)
            let result = evaluator.evaluate(tree: tree)

            let volInfo = try? volumeProvider.volumeInfo(for: targetPath)
            let snapshots = (try? await volumeProvider.listLocalSnapshots(for: volInfo?.mountPath ?? "/")) ?? []
            let breakdown = SystemDataExplainer().explain(
                tree: tree,
                fileSystem: fileSystem,
                volumeInfo: volInfo,
                snapshots: snapshots
            )

            print("=== Reclaim Rules Analysis (Read-Only) ===")
            print("Scanned Path:             \(tree.rootPath)")
            print("Scanned Nodes:            \(tree.nodeCount) (\(formatBytes(tree.totalAllocatedSize)))")
            print("Safe Reclaimable Total:   \(formatBytes(result.totalSafeReclaimableBytes)) (\(result.totalSafeReclaimableBytes) bytes)")
            print("All Reclaimable Total:    \(formatBytes(result.totalAllReclaimableBytes)) (\(result.totalAllReclaimableBytes) bytes)")
            print("Matched Rules:            \(result.suggestions.count)")

            if result.suggestions.isEmpty {
                print("\nNo cleanup rules matched under \(tree.rootPath).")
            } else {
                print("\nRanked Suggestions:")
                for (idx, suggestion) in result.suggestions.enumerated() {
                    let rule = suggestion.rule
                    let preselected = suggestion.isPreselected ? "preselected" : "manual"
                    print(String(
                        format: "  %2d. [%@] %@ (%@) — %@ across %d item(s) [%@, %@]",
                        idx + 1,
                        rule.riskLevel.displayName.uppercased(),
                        rule.title,
                        rule.category,
                        formatBytes(suggestion.totalReclaimableBytes),
                        suggestion.items.count,
                        rule.recommendedAction.displayName,
                        preselected
                    ))
                    for item in suggestion.items.prefix(3) {
                        print("      • \(formatBytes(item.allocatedSize)) — \(item.path)")
                    }
                    if suggestion.items.count > 3 {
                        print("      ... and \(suggestion.items.count - 3) more item(s)")
                    }
                }
            }

            print("\n=== System Data Breakdown ===")
            print("Observed Contributors:    \(formatBytes(breakdown.totalObservedBytes))")
            print("Purgeable Space:          \(formatBytes(breakdown.purgeableBytes))")
            print("Local Snapshots:          \(breakdown.snapshotCount)")
            for bucket in breakdown.buckets where bucket.allocatedBytes > 0 || !bucket.relatedPaths.isEmpty {
                print("  - \(bucket.title) [\(bucket.riskHint.displayName)]: \(formatBytes(bucket.allocatedBytes))")
            }
            print("Note: \(breakdown.explanationFooter)")
            return 0
        } catch {
            fputs("rules evaluation failed for '\(targetPath)': \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    private static func runSynthetic(nodeCount: Int) async -> Int32 {
        let rssStart = currentResidentMemoryBytes()
        let genStart = ContinuousClock.now
        let mockFS = SyntheticFileSystemProvider.generate(targetNodeCount: nodeCount)
        let genElapsed = durationSeconds(since: genStart)

        let scanner = DiskScanner(fileSystem: mockFS)
        let scanStart = ContinuousClock.now

        do {
            let tree = try await scanner.scan(
                configuration: ScanConfiguration(rootPath: mockFS.rootPath, skipOtherMounts: false)
            )
            let scanElapsed = durationSeconds(since: scanStart)
            let rssAfterScan = currentResidentMemoryBytes()

            let treemapStart = ContinuousClock.now
            let treemapRects = SquarifiedTreemapLayout.compute(
                tree: tree,
                rootID: tree.rootID,
                width: 1200,
                height: 800,
                maxDepth: 3,
                maxItems: 400
            )
            let treemapElapsed = durationSeconds(since: treemapStart)

            let sunburstStart = ContinuousClock.now
            let sunburstSlices = SunburstLayout.compute(
                tree: tree,
                rootID: tree.rootID,
                maxDepth: 4,
                minAngleRadians: 0.025
            )
            let sunburstElapsed = durationSeconds(since: sunburstStart)
            let rssEnd = currentResidentMemoryBytes()

            let nodesPerSec = scanElapsed > 0 ? Double(tree.nodeCount) / scanElapsed : 0
            let nodeStride = MemoryLayout<ScanNode>.stride
            let rssDeltaBytes = rssAfterScan > rssStart ? (rssAfterScan - rssStart) : 0

            print("=== Reclaim Synthetic Benchmark ===")
            print("Requested Nodes:  \(nodeCount)")
            print("Generated Nodes:  \(mockFS.totalNodeCount)")
            print("Scanned Nodes:    \(tree.nodeCount)")
            print("Total Allocated:  \(formatBytes(tree.totalAllocatedSize))")
            print("ScanNode Stride:  \(nodeStride) bytes")
            print(String(format: "Tree Generation:  %.4f s", genElapsed))
            print(String(format: "DiskScanner:      %.4f s (%.0f nodes/s)", scanElapsed, nodesPerSec))
            print(String(format: "Treemap Layout:   %.4f s (%d rects)", treemapElapsed, treemapRects.count))
            print(String(format: "Sunburst Layout:  %.4f s (%d slices)", sunburstElapsed, sunburstSlices.count))
            print(String(
                format: "RSS Memory:       %.2f MB (scan delta: +%.2f MB, ~%.1f bytes/node)",
                bytesToMB(rssEnd),
                bytesToMB(rssDeltaBytes),
                tree.nodeCount > 0 ? Double(rssDeltaBytes) / Double(tree.nodeCount) : 0
            ))
            return 0
        } catch {
            fputs("synthetic benchmark failed: \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    // MARK: - Helpers

    private static func printUsage() {
        print("""
        Usage: reclaim-bench <subcommand> [arguments]

        Subcommands:
          scan <path>         Benchmark DiskScanner + MacOSFileSystemProvider on <path>
          volumes             List mounted volumes, purgeable space, Time Machine & FDA status
          rules <path>        Evaluate RuleEvaluator + SystemDataExplainer on <path> (read-only)
          synthetic <count>   Benchmark DiskScanner + Treemap + Sunburst on <count> synthetic nodes
        """)
    }

    private static func resolvePath(_ rawPath: String) -> String {
        let expanded = (rawPath as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded).standardizedFileURL.path
    }

    private static func countFilesAndDirectories(in tree: ScanTree) -> (files: Int, directories: Int) {
        var files = 0
        var directories = 0
        for node in tree.nodes {
            if node.isDirectory && !node.isSymlink {
                directories += 1
            } else {
                files += 1
            }
        }
        return (files, directories)
    }

    private static func durationSeconds(since start: ContinuousClock.Instant) -> TimeInterval {
        let duration = ContinuousClock.now - start
        return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    private static func currentResidentMemoryBytes() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { infoPtr in
            infoPtr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return UInt64(info.resident_size)
    }

    private static func bytesToMB(_ bytes: UInt64) -> Double {
        Double(bytes) / (1024.0 * 1024.0)
    }

    private static func formatBytes(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }
}

// MARK: - In-Memory Synthetic FileSystemProvider

private final class SyntheticFileSystemProvider: FileSystemProvider, @unchecked Sendable {
    let rootPath: String
    let homeDirectoryPath: String = "/Users/synthetic"
    let totalNodeCount: Int

    private let items: [String: FileEntryMetadata]
    private let listings: [String: [FileEntryMetadata]]

    private init(
        rootPath: String,
        totalNodeCount: Int,
        items: [String: FileEntryMetadata],
        listings: [String: [FileEntryMetadata]]
    ) {
        self.rootPath = rootPath
        self.totalNodeCount = totalNodeCount
        self.items = items
        self.listings = listings
    }

    static func generate(targetNodeCount: Int) -> SyntheticFileSystemProvider {
        let root = "/synthetic"
        let now: TimeInterval = 1_760_000_000
        let rootMeta = FileEntryMetadata(
            name: "synthetic",
            path: root,
            allocatedSize: 0,
            logicalSize: 0,
            deviceID: 1,
            inode: 1,
            isDirectory: true,
            modificationDate: now,
            lastAccessDate: now
        )

        var items: [String: FileEntryMetadata] = [root: rootMeta]
        var listings: [String: [FileEntryMetadata]] = [root: []]
        var created = 1

        if targetNodeCount <= 1 {
            return SyntheticFileSystemProvider(rootPath: root, totalNodeCount: 1, items: items, listings: listings)
        }

        // Build a balanced multi-level hierarchy up to `targetNodeCount` nodes.
        var dirQueue: [(path: String, depth: Int)] = [(root, 0)]
        var queueIdx = 0
        var nextInode: UInt64 = 2
        let extensions = ["bin", "jpg", "mp4", "swift", "pdf", "zip", "log"]

        while created < targetNodeCount && queueIdx < dirQueue.count {
            let current = dirQueue[queueIdx]
            queueIdx += 1

            let remaining = targetNodeCount - created
            let fanout = min(remaining, current.depth < 3 ? 12 : 24)
            var entries: [FileEntryMetadata] = []
            entries.reserveCapacity(fanout)

            for i in 0..<fanout {
                let remainingAfterThis = targetNodeCount - (created + 1)
                let shouldMakeDir = current.depth < 4 && (i % 4 == 0) && remainingAfterThis > 0
                let name = shouldMakeDir
                    ? "dir_\(current.depth)_\(i)"
                    : "file_\(nextInode).\(extensions[Int(nextInode) % extensions.count])"
                let childPath = "\(current.path)/\(name)"
                let size = shouldMakeDir ? 0 : UInt64(((Int(nextInode) % 64) + 1) * 4096)

                let meta = FileEntryMetadata(
                    name: name,
                    path: childPath,
                    allocatedSize: size,
                    logicalSize: size,
                    deviceID: 1,
                    inode: nextInode,
                    isDirectory: shouldMakeDir,
                    modificationDate: now - TimeInterval((nextInode % 365) * 86_400),
                    lastAccessDate: now - TimeInterval((nextInode % 180) * 86_400)
                )
                nextInode += 1
                created += 1

                items[childPath] = meta
                entries.append(meta)
                if shouldMakeDir {
                    listings[childPath] = []
                    dirQueue.append((childPath, current.depth + 1))
                }
            }
            listings[current.path] = entries
        }

        // If any nodes remain because leaf dirs filled up, append remaining files to the last directory or root.
        let overflowDir = dirQueue.last?.path ?? root
        var overflowEntries = listings[overflowDir] ?? []
        while created < targetNodeCount {
            let name = "extra_\(nextInode).dat"
            let childPath = "\(overflowDir)/\(name)"
            let size = UInt64(((Int(nextInode) % 32) + 1) * 4096)
            let meta = FileEntryMetadata(
                name: name,
                path: childPath,
                allocatedSize: size,
                logicalSize: size,
                deviceID: 1,
                inode: nextInode,
                isDirectory: false,
                modificationDate: now,
                lastAccessDate: now
            )
            nextInode += 1
            created += 1
            items[childPath] = meta
            overflowEntries.append(meta)
        }
        listings[overflowDir] = overflowEntries

        return SyntheticFileSystemProvider(
            rootPath: root,
            totalNodeCount: created,
            items: items,
            listings: listings
        )
    }

    func listDirectory(at path: String) throws -> DirectoryListing {
        guard let entries = listings[path] else {
            throw PlatformError.itemNotFound(path: path)
        }
        return DirectoryListing(entries: entries)
    }

    func statItem(at path: String) throws -> FileEntryMetadata {
        guard let item = items[path] else {
            throw PlatformError.itemNotFound(path: path)
        }
        return item
    }

    func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool { false }
    func isFileInUse(at path: String) -> Bool { false }
    func ownerAppName(for path: String) -> String? { nil }
    func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool { false }
    func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data { Data() }
    func moveItem(from sourcePath: String, to destinationPath: String) throws {}
    func compressItem(at sourcePath: String, to archivePath: String) throws {}
    func exists(at path: String) -> Bool { items[path] != nil }
}

await ReclaimCLI.main()
