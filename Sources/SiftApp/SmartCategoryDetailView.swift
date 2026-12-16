import AppKit
import PlatformAbstraction
import QuickLookThumbnailing
import RulesEngine
import ScannerCore
import SwiftUI

private enum DuplicateMode: String, CaseIterable, Identifiable {
    case exactSHA256 = "Exact Duplicates (SHA-256)"
    case similarPhotos = "Similar Photos (Visual dHash)"

    var id: String { rawValue }
}

struct SmartCategoryDetailView: View {
    @Environment(AppState.self) private var appState
    let category: SmartCategoryKind

    @State private var checkedNodeIDs: Set<NodeID> = []
    @State private var checkedDuplicatePaths: Set<String> = []
    @State private var checkedSimilarPhotoPaths: Set<String> = []
    @State private var duplicateMode: DuplicateMode = .exactSHA256
    @State private var searchText: String = ""

    private var summary: SmartCategorySummary? {
        appState.smartCategories.first(where: { $0.category == category })
    }

    var body: some View {
        VStack(spacing: 0) {
            if appState.scanTree == nil {
                ContentUnavailableView(
                    "Scan a Volume First",
                    systemImage: category.systemImage,
                    description: Text("Run a scan to inspect \(category.displayTitle).")
                )
            } else if category == .duplicates {
                duplicatesView
            } else {
                standardCategoryView
            }
        }
        .onChange(of: category) { _, _ in
            checkedNodeIDs = []
            searchText = ""
        }
    }

    // MARK: - Duplicates & Similar Photos View

    private var duplicatesView: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(duplicateMode == .exactSHA256
                             ? "Exact Duplicates (SHA-256 Verified)"
                             : appState.l("Similar Photos") + " (Visual dHash)")
                            .font(.title2.bold())
                        if duplicateMode == .exactSHA256 {
                            let wasted = appState.duplicateGroups.reduce(UInt64(0)) { $0 &+ $1.wastedBytes }
                            Text("\(appState.duplicateGroups.count) duplicate group\(appState.duplicateGroups.count == 1 ? "" : "s") • \(appState.formatBytes(wasted)) potential savings")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        } else {
                            let savings = appState.similarPhotoGroups.reduce(UInt64(0)) { $0 &+ $1.potentialSavingsBytes }
                            Text("\(appState.similarPhotoGroups.count) similar photo cluster\(appState.similarPhotoGroups.count == 1 ? "" : "s") • \(appState.formatBytes(savings)) potential savings")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if duplicateMode == .exactSHA256 {
                        Button {
                            appState.runDuplicatesScan()
                        } label: {
                            Label(appState.isFindingDuplicates ? "Scanning…" : "Find Duplicates", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.reclaimSecondary)
                        .disabled(appState.isFindingDuplicates)

                        Button {
                            stageCheckedDuplicates()
                        } label: {
                            Label("Add Checked Copies (\(checkedDuplicatePaths.count))", systemImage: "basket.fill")
                        }
                        .buttonStyle(.reclaimPrimary)
                        .disabled(checkedDuplicatePaths.isEmpty)
                    } else {
                        Button {
                            appState.runSimilarPhotosScan()
                        } label: {
                            Label(appState.isFindingSimilarPhotos ? "Scanning…" : "Find Similar Photos", systemImage: "photo.on.rectangle.angled")
                        }
                        .buttonStyle(.reclaimSecondary)
                        .disabled(appState.isFindingSimilarPhotos)

                        Button {
                            stageCheckedSimilarPhotos()
                        } label: {
                            Label(appState.l("Add Checked to Collector") + " (\(checkedSimilarPhotoPaths.count))", systemImage: "basket.fill")
                        }
                        .buttonStyle(.reclaimPrimary)
                        .disabled(checkedSimilarPhotoPaths.isEmpty)
                    }
                }

                Picker("Detection Mode", selection: $duplicateMode) {
                    Text("Exact Duplicates (SHA-256)").tag(DuplicateMode.exactSHA256)
                    Text("Similar Photos (Visual dHash)").tag(DuplicateMode.similarPhotos)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 460, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .background(.bar)

            Divider()

            // Safety Banner — never auto-select originals
            HStack(spacing: 10) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(.blue)
                Text("Safety Rule: Reclaim never auto-selects originals or copies for deletion. Every file is unchecked by default — review thumbnails and paths, and check only the copies you want to remove.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(.blue.opacity(0.08))

            Divider()

            if duplicateMode == .exactSHA256 {
                exactDuplicatesBody
            } else {
                similarPhotosBody
            }
        }
    }

    @ViewBuilder
    private var exactDuplicatesBody: some View {
        if appState.isFindingDuplicates {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Comparing file sizes, 4 KB headers, and full SHA-256 checksums…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if appState.duplicateGroups.isEmpty {
            ContentUnavailableView {
                Label("No Duplicates Loaded", systemImage: "doc.on.doc")
            } description: {
                Text("Click “Find Duplicates” to scan files ≥ 1 MB using a 3-stage SHA-256 pipeline.")
            } actions: {
                Button("Find Duplicates") {
                    appState.runDuplicatesScan()
                }
                .buttonStyle(.reclaimPrimary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(appState.duplicateGroups) { group in
                        duplicateGroupCard(group)
                    }
                }
                .padding(18)
            }
        }
    }

    @ViewBuilder
    private var similarPhotosBody: some View {
        if appState.isFindingSimilarPhotos {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Computing 64-bit perceptual difference hashes (dHash) across images…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if appState.similarPhotoGroups.isEmpty {
            ContentUnavailableView {
                Label("No Similar Photos Loaded", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("Click “Find Similar Photos” to cluster visually similar images using perceptual 64-bit dHash.")
            } actions: {
                Button("Find Similar Photos") {
                    appState.runSimilarPhotosScan()
                }
                .buttonStyle(.reclaimPrimary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(appState.similarPhotoGroups) { group in
                        similarPhotoGroupCard(group)
                    }
                }
                .padding(18)
            }
        }
    }

    private func similarPhotoGroupCard(_ group: SimilarPhotoGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(group.maxHammingDistance == 0 ? "Exact Visual Match (dHash 0)" : "Hamming Distance ≤ \(group.maxHammingDistance)")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(group.maxHammingDistance <= 2 ? .purple : .blue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((group.maxHammingDistance <= 2 ? Color.purple : Color.blue).opacity(0.14), in: Capsule())

                Text("\(group.paths.count) photos • \(appState.formatBytes(group.totalBytes)) total")
                    .font(.callout.weight(.medium))

                Spacer()

                Text("Potential savings: \(appState.formatBytes(group.potentialSavingsBytes))")
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.orange)
            }

            Divider()

            ForEach(Array(zip(group.nodeIDs, group.paths)), id: \.1) { nodeID, path in
                let itemSize = appState.scanTree?.node(id: nodeID)?.allocatedSize ?? 0
                HStack(spacing: 10) {
                    Toggle("", isOn: Binding(
                        get: { checkedSimilarPhotoPaths.contains(path) },
                        set: { isOn in
                            if isOn {
                                checkedSimilarPhotoPaths.insert(path)
                            } else {
                                checkedSimilarPhotoPaths.remove(path)
                            }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.checkbox)

                    SimilarPhotoThumbnail(path: path)
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                            .font(.callout.weight(.medium))
                        Text(path)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer()

                    Text(appState.formatBytes(itemSize))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Button {
                        appState.selectNode(nodeID)
                        QuickLookCoordinator.shared.openPreview(for: path)
                    } label: {
                        Image(systemName: "eye")
                    }
                    .buttonStyle(.reclaimGhost)
                    .controlSize(.small)
                    .help("Quick Look")

                    Button {
                        appState.permissionsProvider.revealInFileBrowser(path: path)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.reclaimGhost)
                    .controlSize(.small)
                    .help("Reveal in Finder")
                }
                .padding(.vertical, 3)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 1))
    }

    private func stageCheckedSimilarPhotos() {
        var staged: [(path: String, name: String, size: UInt64, nodeID: NodeID?, risk: RiskLevel, reason: String)] = []
        for group in appState.similarPhotoGroups {
            for (nodeID, path) in zip(group.nodeIDs, group.paths) where checkedSimilarPhotoPaths.contains(path) {
                let itemSize = appState.scanTree?.node(id: nodeID)?.allocatedSize ?? 0
                staged.append((
                    path: path,
                    name: URL(fileURLWithPath: path).lastPathComponent,
                    size: itemSize,
                    nodeID: nodeID,
                    risk: .review,
                    reason: "Visually similar photo (dHash distance ≤ \(group.maxHammingDistance))"
                ))
            }
        }
        appState.addPathsToCollector(staged)
        checkedSimilarPhotoPaths.removeAll()
    }

    private func duplicateGroupCard(_ group: DuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SHA-256: \(String(group.sha256.prefix(12)))…")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())

                Text("\(group.paths.count) copies • \(appState.formatBytes(group.fileSize)) each")
                    .font(.callout.weight(.medium))

                Spacer()

                Text("Wasted: \(appState.formatBytes(group.wastedBytes))")
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.orange)
            }

            Divider()

            ForEach(Array(zip(group.nodeIDs, group.paths)), id: \.1) { nodeID, path in
                HStack(spacing: 10) {
                    Toggle("", isOn: Binding(
                        get: { checkedDuplicatePaths.contains(path) },
                        set: { isOn in
                            if isOn {
                                checkedDuplicatePaths.insert(path)
                            } else {
                                checkedDuplicatePaths.remove(path)
                            }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.checkbox)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                            .font(.callout.weight(.medium))
                        Text(path)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer()

                    Button {
                        appState.selectNode(nodeID)
                        QuickLookCoordinator.shared.openPreview(for: path)
                    } label: {
                        Image(systemName: "eye")
                    }
                    .buttonStyle(.reclaimGhost)
                    .controlSize(.small)
                    .help("Quick Look")

                    Button {
                        appState.permissionsProvider.revealInFileBrowser(path: path)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.reclaimGhost)
                    .controlSize(.small)
                    .help("Reveal in Finder")
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 1))
    }

    private func stageCheckedDuplicates() {
        var staged: [(path: String, name: String, size: UInt64, nodeID: NodeID?, risk: RiskLevel, reason: String)] = []
        for group in appState.duplicateGroups {
            for (nodeID, path) in zip(group.nodeIDs, group.paths) where checkedDuplicatePaths.contains(path) {
                staged.append((
                    path: path,
                    name: URL(fileURLWithPath: path).lastPathComponent,
                    size: group.fileSize,
                    nodeID: nodeID,
                    risk: .review,
                    reason: "Exact SHA-256 duplicate copy (\(String(group.sha256.prefix(10)))…)"
                ))
            }
        }
        appState.addPathsToCollector(staged)
        checkedDuplicatePaths.removeAll()
    }

    // MARK: - Standard Category View

    private var standardCategoryView: some View {
        let tree = appState.scanTree!
        let allIDs = summary?.nodeIDs ?? []
        let filteredIDs: [NodeID]
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            filteredIDs = allIDs
        } else {
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            filteredIDs = allIDs.filter {
                tree.name(of: $0).localizedCaseInsensitiveContains(query) ||
                tree.path(of: $0).localizedCaseInsensitiveContains(query)
            }
        }

        let selectedBytes = checkedNodeIDs.reduce(UInt64(0)) { acc, id in
            acc &+ (tree.node(id: id)?.allocatedSize ?? 0)
        }

        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(category.displayTitle, systemImage: category.systemImage)
                        .font(.title2.bold())
                    Text("\(allIDs.count) item\(allIDs.count == 1 ? "" : "s") • \(appState.formatBytes(summary?.totalBytes ?? 0)) total")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                TextField("Filter items…", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)

                Button {
                    stageCheckedNodes(in: tree)
                } label: {
                    Label("Add Selected (\(appState.formatBytes(selectedBytes)))", systemImage: "basket.fill")
                }
                .buttonStyle(.reclaimPrimary)
                .disabled(checkedNodeIDs.isEmpty)
            }
            .padding(18)
            .background(.bar)

            Divider()

            if let hint = categoryGuidance {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !filteredIDs.isEmpty {
                        Button("Select All") {
                            checkedNodeIDs.formUnion(filteredIDs)
                        }
                        .buttonStyle(.reclaimLink)
                        .controlSize(.small)
                        Button("Clear Selection") {
                            checkedNodeIDs.removeAll()
                        }
                        .buttonStyle(.reclaimLink)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(.quaternary.opacity(0.25))
                Divider()
            }

            if filteredIDs.isEmpty {
                ContentUnavailableView(
                    "Nothing Found in \(category.displayTitle)",
                    systemImage: category.systemImage,
                    description: Text("No matching items were found in the current scan.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredIDs.prefix(500), id: \.self) { nodeID in
                    if let node = tree.node(id: nodeID) {
                        let path = tree.path(of: nodeID)
                        let name = tree.name(of: nodeID)

                        HStack(spacing: 10) {
                            Toggle("", isOn: Binding(
                                get: { checkedNodeIDs.contains(nodeID) },
                                set: { isOn in
                                    if isOn {
                                        checkedNodeIDs.insert(nodeID)
                                    } else {
                                        checkedNodeIDs.remove(nodeID)
                                    }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)

                            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                .resizable()
                                .frame(width: 20, height: 20)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(name)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                Text(path)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Text(appState.formatBytes(node.allocatedSize))
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)

                            if path.lowercased().hasSuffix(".app") {
                                Button("Uninstall…") {
                                    appState.appUninstallTargetPath = path
                                }
                                .buttonStyle(.reclaimSecondary)
                                .controlSize(.small)
                            }

                            Button {
                                appState.selectNode(nodeID)
                                QuickLookCoordinator.shared.openPreview(for: path)
                            } label: {
                                Image(systemName: "eye")
                            }
                            .buttonStyle(.reclaimGhost)
                            .controlSize(.small)
                            .help("Quick Look")

                            Button {
                                appState.jumpToNodeInExplorer(nodeID)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .buttonStyle(.reclaimGhost)
                            .controlSize(.small)
                            .help("Show in Explorer")

                            Button {
                                appState.permissionsProvider.revealInFileBrowser(path: path)
                            } label: {
                                Image(systemName: "folder")
                            }
                            .buttonStyle(.reclaimGhost)
                            .controlSize(.small)
                            .help("Reveal in Finder")
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
    }

    private var categoryGuidance: String? {
        switch category {
        case .largeFiles:
            "Files ≥ \(appState.largeFileThresholdMB) MB. Verify whether you still need large videos, disk images, or archives before moving to Trash."
        case .oldAndUnused:
            "Files not opened or modified for at least \(appState.oldFileThresholdDays) days."
        case .downloads:
            "Items in ~/Downloads. Installers (.dmg / .pkg) and old archives are often safe to remove."
        case .cachesAndLogs:
            "Caches and logs are typically regenerated by macOS and apps automatically."
        case .developerData:
            "Xcode DerivedData, Simulators, node_modules, virtual environments, and package caches."
        case .appLeftovers:
            "Application Support, Containers, and Saved State folders — verify whether the owning app is still installed."
        case .mailAndMessages:
            "Mail & Messages storage. Core databases are protected by Safety Guard; only Mail Downloads or attachments can be reviewed."
        case .iosBackups:
            "Local iPhone/iPad backups. Consider archiving to an external drive rather than deleting."
        case .trash:
            "Items already in ~/.Trash that are still taking up space until emptied."
        case .duplicates:
            nil
        }
    }

    private func stageCheckedNodes(in tree: ScanTree) {
        var batch: [(path: String, name: String, size: UInt64, nodeID: NodeID?, risk: RiskLevel, reason: String)] = []
        for nodeID in checkedNodeIDs {
            guard let node = tree.node(id: nodeID) else { continue }
            let path = tree.path(of: nodeID)
            if path.lowercased().hasSuffix(".app") {
                appState.appUninstallTargetPath = path
                continue
            }
            let rule = appState.explainRule(for: path)
            batch.append((
                path: path,
                name: tree.name(of: nodeID),
                size: node.allocatedSize,
                nodeID: nodeID,
                risk: rule?.riskLevel ?? .review,
                reason: rule?.explanation ?? "Selected from \(category.displayTitle)"
            ))
        }
        if !batch.isEmpty {
            appState.addPathsToCollector(batch)
        }
        checkedNodeIDs.removeAll()
    }
}

private struct SimilarPhotoThumbnail: View {
    let path: String
    @State private var thumbnail: NSImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .scaledToFit()
            }
        }
        .task(id: path) {
            let url = URL(fileURLWithPath: path)
            if let cgImage = await Self.loadThumbnailCGImage(at: url) {
                thumbnail = NSImage(cgImage: cgImage, size: NSSize(width: 48, height: 48))
            }
        }
    }

    private nonisolated static func loadThumbnailCGImage(at url: URL) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let request = QLThumbnailGenerator.Request(
                fileAt: url,
                size: CGSize(width: 96, height: 96),
                scale: 2.0,
                representationTypes: .thumbnail
            )
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                continuation.resume(returning: rep?.cgImage)
            }
        }
    }
}
