import Foundation
import PlatformAbstraction
import ScannerCore

/// Plain-language category explaining a contributor to macOS "System Data".
public struct SystemDataBucket: Sendable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let plainLanguageSummary: String
    public let allocatedBytes: UInt64
    public let whatYouCanDo: String
    public let relatedPaths: [String]
    public let riskHint: RiskLevel

    public init(
        id: String,
        title: String,
        plainLanguageSummary: String,
        allocatedBytes: UInt64,
        whatYouCanDo: String,
        relatedPaths: [String],
        riskHint: RiskLevel
    ) {
        self.id = id
        self.title = title
        self.plainLanguageSummary = plainLanguageSummary
        self.allocatedBytes = allocatedBytes
        self.whatYouCanDo = whatYouCanDo
        self.relatedPaths = relatedPaths
        self.riskHint = riskHint
    }
}

/// Complete plain-language breakdown of observed System Data contributors.
public struct SystemDataBreakdown: Sendable {
    public let totalObservedBytes: UInt64
    public let buckets: [SystemDataBucket]
    public let purgeableBytes: UInt64
    public let snapshotCount: Int
    public let explanationFooter: String

    public init(
        totalObservedBytes: UInt64,
        buckets: [SystemDataBucket],
        purgeableBytes: UInt64,
        snapshotCount: Int,
        explanationFooter: String
    ) {
        self.totalObservedBytes = totalObservedBytes
        self.buckets = buckets
        self.purgeableBytes = purgeableBytes
        self.snapshotCount = snapshotCount
        self.explanationFooter = explanationFooter
    }
}

/// Translates `ScanTree`, volume capacity metadata, and APFS local snapshots into plain-language System Data buckets.
public struct SystemDataExplainer: Sendable {
    public init() {}

    /// Builds a `SystemDataBreakdown` using the user's home directory from `fileSystem`.
    public func explain(
        tree: ScanTree,
        fileSystem: any FileSystemProvider,
        volumeInfo: VolumeInfo? = nil,
        snapshots: [LocalSnapshotInfo] = []
    ) -> SystemDataBreakdown {
        explain(
            tree: tree,
            homePath: fileSystem.homeDirectoryPath,
            volumeInfo: volumeInfo,
            snapshots: snapshots
        )
    }

    /// Builds a `SystemDataBreakdown` from a scanned `ScanTree`, optional `VolumeInfo`, and local snapshots.
    public func explain(
        tree: ScanTree,
        homePath: String,
        volumeInfo: VolumeInfo? = nil,
        snapshots: [LocalSnapshotInfo] = []
    ) -> SystemDataBreakdown {
        let home = ScanTree.normalizePath(homePath)
        func homeJoined(_ relative: String) -> String {
            home == "/" ? "/\(relative)" : "\(home)/\(relative)"
        }

        // Order matters: more specific subpaths are measured before broader parent folders
        // so overlapping subtrees (like Homebrew inside ~/Library/Caches) are never double-counted.
        var claimedSubtreeIDs: Set<NodeID> = []

        let iosBackupMeasure = measure(
            paths: [homeJoined("Library/Application Support/MobileSync/Backup")],
            in: tree,
            claimed: &claimedSubtreeIDs
        )

        let mailMessagesMeasure = measure(
            paths: [
                homeJoined("Library/Mail"),
                homeJoined("Library/Messages/Attachments"),
                homeJoined("Library/Containers/com.apple.mail/Data/Library/Mail Downloads"),
                homeJoined("Library/Group Containers/group.com.apple.mail")
            ],
            in: tree,
            claimed: &claimedSubtreeIDs
        )

        let containersMeasure = measure(
            paths: [
                homeJoined("Library/Containers/com.docker.docker"),
                homeJoined("Library/Group Containers/group.com.docker"),
                homeJoined(".docker"),
                homeJoined(".orbstack"),
                homeJoined("OrbStack"),
                homeJoined(".colima"),
                homeJoined("Library/Containers/com.utmapp.UTM"),
                homeJoined("Parallels"),
                homeJoined("Virtual Machines.localized")
            ],
            in: tree,
            claimed: &claimedSubtreeIDs
        )

        let developerMeasure = measure(
            paths: [
                homeJoined("Library/Developer"),
                homeJoined(".gradle"),
                homeJoined(".m2/repository"),
                homeJoined(".cargo/registry"),
                homeJoined(".npm/_cacache"),
                homeJoined(".pnpm-store"),
                homeJoined("Library/pnpm/store"),
                homeJoined("Library/Caches/Homebrew"),
                homeJoined("Library/Caches/Yarn"),
                homeJoined("Library/Caches/CocoaPods"),
                homeJoined("Library/Caches/pip")
            ],
            in: tree,
            claimed: &claimedSubtreeIDs
        )

        let logsMeasure = measure(
            paths: [
                homeJoined("Library/Logs"),
                "/Library/Logs",
                "/private/var/log",
                homeJoined("Library/Application Support/CrashReporter")
            ],
            in: tree,
            claimed: &claimedSubtreeIDs
        )

        let cachesMeasure = measure(
            paths: [
                homeJoined("Library/Caches"),
                "/Library/Caches",
                "/private/var/folders",
                "/private/tmp",
                homeJoined("Library/Saved Application State"),
                homeJoined("Library/HTTPStorages")
            ],
            in: tree,
            claimed: &claimedSubtreeIDs
        )

        let purgeableBytes = volumeInfo?.purgeableBytes ?? 0
        let snapshotCount = snapshots.count
        let snapshotMounts = Array(Set(snapshots.map(\.mountPath))).sorted()

        let snapshotSummary: String
        if snapshotCount == 0 {
            snapshotSummary = "No local APFS Time Machine snapshots were detected on this volume."
        } else {
            snapshotSummary = "\(snapshotCount) local APFS snapshot\(snapshotCount == 1 ? "" : "s") held on disk for quick rollback between backups. macOS automatically thins them when free space drops."
        }

        let purgeableSummary: String
        if purgeableBytes > 0 {
            purgeableSummary = "macOS marks this space as automatically reclaimable (cached downloads, APFS purgeable blocks, and thinned snapshots) when apps request more storage."
        } else {
            purgeableSummary = "No additional macOS-managed purgeable space is currently reported for this volume."
        }

        var buckets: [SystemDataBucket] = [
            SystemDataBucket(
                id: "caches-and-temp",
                title: "Caches & Temp",
                plainLanguageSummary: "Temporary app caches, browser caches, and macOS scratch files stored to speed up everyday tasks.",
                allocatedBytes: cachesMeasure.bytes,
                whatYouCanDo: "Safe to trim third-party app caches in Cleanup; apps recreate them automatically when needed.",
                relatedPaths: cachesMeasure.existingPaths,
                riskHint: .safe
            ),
            SystemDataBucket(
                id: "xcode-and-developer",
                title: "Xcode & Developer Tools",
                plainLanguageSummary: "Xcode DerivedData, simulators, device symbols, Homebrew bottles, and language package caches.",
                allocatedBytes: developerMeasure.bytes,
                whatYouCanDo: "Clear DerivedData safely, run 'xcrun simctl delete unavailable' or 'brew cleanup', and review old Xcode Archives.",
                relatedPaths: developerMeasure.existingPaths,
                riskHint: .review
            ),
            SystemDataBucket(
                id: "containers-vms-docker",
                title: "Containers, VMs & Docker",
                plainLanguageSummary: "Docker Desktop disk images, local Kubernetes/OrbStack/Colima runtimes, and virtual machine disks.",
                allocatedBytes: containersMeasure.bytes,
                whatYouCanDo: "Manage inside Docker Desktop or run 'docker system prune' — never delete Docker.raw directly while Docker is running.",
                relatedPaths: containersMeasure.existingPaths,
                riskHint: .advanced
            ),
            SystemDataBucket(
                id: "mail-and-messages",
                title: "Mail & Messages Attachments",
                plainLanguageSummary: "Locally cached email messages, Mail Downloads, and Messages photo/video attachments.",
                allocatedBytes: mailMessagesMeasure.bytes,
                whatYouCanDo: "Review large Mail Downloads or manage attachments directly inside Apple Mail and Messages.",
                relatedPaths: mailMessagesMeasure.existingPaths,
                riskHint: .review
            ),
            SystemDataBucket(
                id: "logs-and-diagnostics",
                title: "Logs & Diagnostics",
                plainLanguageSummary: "Historical app logs, crash reports, and system diagnostic traces.",
                allocatedBytes: logsMeasure.bytes,
                whatYouCanDo: "Old logs (> 30 days) in ~/Library/Logs can be safely moved to Trash.",
                relatedPaths: logsMeasure.existingPaths,
                riskHint: .safe
            ),
            SystemDataBucket(
                id: "ios-backups",
                title: "iOS Backups",
                plainLanguageSummary: "Full local backups of iPhones and iPads stored by Finder or Apple Devices.",
                allocatedBytes: iosBackupMeasure.bytes,
                whatYouCanDo: "Archive old backups to an external drive or delete superseded device backups via Finder.",
                relatedPaths: iosBackupMeasure.existingPaths,
                riskHint: .review
            ),
            SystemDataBucket(
                id: "local-snapshots",
                title: "Local Time Machine Snapshots",
                plainLanguageSummary: snapshotSummary,
                allocatedBytes: 0,
                whatYouCanDo: snapshotCount > 0
                    ? "Open Snapshots to inspect or safely thin local snapshots via tmutil."
                    : "Nothing needed — local snapshots are managed automatically by Time Machine.",
                relatedPaths: snapshotMounts,
                riskHint: .review
            ),
            SystemDataBucket(
                id: "purgeable-space",
                title: "Purgeable Space",
                plainLanguageSummary: purgeableSummary,
                allocatedBytes: purgeableBytes,
                whatYouCanDo: "Finder already counts purgeable space in 'Available'; macOS frees it automatically when needed.",
                relatedPaths: volumeInfo.map { [$0.mountPath] } ?? [],
                riskHint: .safe
            )
        ]

        buckets.sort { lhs, rhs in
            if lhs.allocatedBytes != rhs.allocatedBytes {
                return lhs.allocatedBytes > rhs.allocatedBytes
            }
            return lhs.title < rhs.title
        }

        let observedFilesystemBytes = cachesMeasure.bytes
            &+ developerMeasure.bytes
            &+ containersMeasure.bytes
            &+ mailMessagesMeasure.bytes
            &+ logsMeasure.bytes
            &+ iosBackupMeasure.bytes

        let footer: String
        if tree.unreadableAreas.isEmpty {
            footer = "System Data totals reflect all observed directories in the current scan. Purgeable space and local APFS snapshots may overlap with Finder's System Data estimate."
        } else {
            footer = "Some protected areas (\(tree.unreadableAreas.count)) could not be read without Full Disk Access, so actual macOS System Data may be higher."
        }

        return SystemDataBreakdown(
            totalObservedBytes: observedFilesystemBytes,
            buckets: buckets,
            purgeableBytes: purgeableBytes,
            snapshotCount: snapshotCount,
            explanationFooter: footer
        )
    }

    // MARK: - Subtree Accounting

    private struct PathMeasurement {
        let bytes: UInt64
        let existingPaths: [String]
    }

    private func measure(
        paths: [String],
        in tree: ScanTree,
        claimed: inout Set<NodeID>
    ) -> PathMeasurement {
        var totalBytes: UInt64 = 0
        var existingPaths: [String] = []
        var seenPaths: Set<String> = []

        for path in paths {
            let normalized = ScanTree.normalizePath(path)
            guard seenPaths.insert(normalized).inserted,
                  let nodeID = tree.findNode(byPath: normalized) else {
                continue
            }

            let bytes = unclaimedAllocatedBytes(under: nodeID, in: tree, claimed: claimed)
            existingPaths.append(normalized)
            totalBytes &+= bytes
            claimed.insert(nodeID)
        }

        return PathMeasurement(bytes: totalBytes, existingPaths: existingPaths)
    }

    /// Computes allocated bytes under `rootID`, subtracting any descendant subtrees already claimed by earlier buckets.
    private func unclaimedAllocatedBytes(
        under rootID: NodeID,
        in tree: ScanTree,
        claimed: Set<NodeID>
    ) -> UInt64 {
        if claimed.contains(rootID) {
            return 0
        }
        guard let rootNode = tree.node(id: rootID) else {
            return 0
        }
        if claimed.isEmpty {
            return rootNode.allocatedSize
        }

        // Subtract any claimed nodes found inside `rootID`'s subtree.
        var subtracted: UInt64 = 0
        var stack: [NodeID] = tree.children(of: rootID)
        while let currentID = stack.popLast() {
            if claimed.contains(currentID) {
                subtracted &+= tree.node(id: currentID)?.allocatedSize ?? 0
                continue
            }
            if let node = tree.node(id: currentID), node.isDirectory, node.firstChild != invalidNodeID {
                stack.append(contentsOf: tree.children(of: currentID))
            }
        }

        return rootNode.allocatedSize > subtracted ? (rootNode.allocatedSize - subtracted) : 0
    }
}
