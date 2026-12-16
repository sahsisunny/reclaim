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
        .onChange(of: summary?.nodeIDs.count ?? 0) { _, _ in
            let validIDs = Set(summary?.nodeIDs ?? [])
            checkedNodeIDs = checkedNodeIDs.intersection(validIDs)
        }
        .onChange(of: appState.duplicateGroups.count) { _, _ in
            let validPaths = Set(appState.duplicateGroups.flatMap(\.paths))
            checkedDuplicatePaths = checkedDuplicatePaths.intersection(validPaths)
        }
        .onChange(of: appState.similarPhotoGroups.count) { _, _ in
            let validPaths = Set(appState.similarPhotoGroups.flatMap(\.paths))
            checkedSimilarPhotoPaths = checkedSimilarPhotoPaths.intersection(validPaths)
        }
    }

    // MARK: - Duplicates & Similar Photos View

    private var duplicatesView: some View {
        VStack(spacing: 0) {
            ReclaimControlBar {
                HStack(spacing: 12) {
                    Picker("Detection Mode", selection: $duplicateMode) {
                        Text("Exact Duplicates (SHA-256)").tag(DuplicateMode.exactSHA256)
                        Text("Similar Photos (Visual dHash)").tag(DuplicateMode.similarPhotos)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 420)

                    Spacer()

                    if duplicateMode == .exactSHA256 {
                        let wasted = appState.duplicateGroups.reduce(UInt64(0)) { $0 &+ $1.wastedBytes }
                        if !appState.duplicateGroups.isEmpty {
                            Text("\(appState.duplicateGroups.count) groups • \(appState.formatBytes(wasted)) wasted")
                                .font(ReclaimTypography.secondary.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            appState.runDuplicatesScan()
                        } label: {
                            Label(appState.isFindingDuplicates ? "Scanning…" : "Find Duplicates", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                        .disabled(appState.isFindingDuplicates)

                        Button {
                            stageCheckedDuplicates()
                        } label: {
                            Label("Add Checked (\(checkedDuplicatePaths.count))", systemImage: "basket.fill")
                        }
                        .buttonStyle(.reclaimPrimary)
                        .controlSize(.small)
                        .disabled(checkedDuplicatePaths.isEmpty)
                    } else {
                        let savings = appState.similarPhotoGroups.reduce(UInt64(0)) { $0 &+ $1.potentialSavingsBytes }
                        if !appState.similarPhotoGroups.isEmpty {
                            Text("\(appState.similarPhotoGroups.count) clusters • \(appState.formatBytes(savings)) savings")
                                .font(ReclaimTypography.secondary.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            appState.runSimilarPhotosScan()
                        } label: {
                            Label(appState.isFindingSimilarPhotos ? "Scanning…" : "Find Similar Photos", systemImage: "photo.on.rectangle.angled")
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                        .disabled(appState.isFindingSimilarPhotos)

                        Button {
                            stageCheckedSimilarPhotos()
                        } label: {
                            Label(appState.l("Add Checked to Collector") + " (\(checkedSimilarPhotoPaths.count))", systemImage: "basket.fill")
                        }
                        .buttonStyle(.reclaimPrimary)
                        .controlSize(.small)
                        .disabled(checkedSimilarPhotoPaths.isEmpty)
                    }
                }
            }

            if duplicateMode == .exactSHA256 {
                exactDuplicatesBody
            } else {
                similarPhotosBody
            }
        }
    }

    private var duplicateSafetyBanner: some View {
        ReclaimBanner(
            icon: "checkmark.shield.fill",
            tint: .blue,
            title: "Original Files Never Auto-Selected",
            message: "Review thumbnails and paths, then check only the copies you want to move to Trash."
        )
    }

    @ViewBuilder
    private var exactDuplicatesBody: some View {
        if appState.isFindingDuplicates {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Comparing file sizes, 4 KB headers, and full SHA-256 checksums…")
                    .font(ReclaimTypography.body)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if appState.duplicateGroups.isEmpty {
            ReclaimPageScrollView {
                duplicateSafetyBanner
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
                .padding(.top, 40)
            }
        } else {
            ReclaimPageScrollView {
                duplicateSafetyBanner
                ForEach(appState.duplicateGroups) { group in
                    duplicateGroupCard(group)
                }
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
                    .font(ReclaimTypography.body)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if appState.similarPhotoGroups.isEmpty {
            ReclaimPageScrollView {
                duplicateSafetyBanner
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
                .padding(.top, 40)
            }
        } else {
            ReclaimPageScrollView {
                duplicateSafetyBanner
                ForEach(appState.similarPhotoGroups) { group in
                    similarPhotoGroupCard(group)
                }
            }
        }
    }

    private func similarPhotoGroupCard(_ group: SimilarPhotoGroup) -> some View {
        ReclaimCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ReclaimStatusPill(
                        text: group.maxHammingDistance == 0 ? "Exact Visual Match (dHash 0)" : "Hamming Distance ≤ \(group.maxHammingDistance)",
                        tint: group.maxHammingDistance <= 2 ? .purple : .blue
                    )

                    Text("\(group.paths.count) photos • \(appState.formatBytes(group.totalBytes)) total")
                        .font(ReclaimTypography.bodyMedium)

                    Spacer()

                    Text("Potential savings: \(appState.formatBytes(group.potentialSavingsBytes))")
                        .font(ReclaimTypography.bodyStrong.monospacedDigit())
                        .foregroundStyle(.orange)
                }

                Divider().opacity(0.45)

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
                                .font(ReclaimTypography.bodyMedium)
                            Text(path)
                                .font(ReclaimTypography.secondaryMono)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(appState.formatBytes(itemSize))
                            .font(ReclaimTypography.bodyNumeric)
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
                    .reclaimRowSurface()
                }
            }
        }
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
        ReclaimCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ReclaimStatusPill(
                        text: "SHA-256: \(String(group.sha256.prefix(12)))…",
                        tint: .secondary
                    )

                    Text("\(group.paths.count) copies • \(appState.formatBytes(group.fileSize)) each")
                        .font(ReclaimTypography.bodyMedium)

                    Spacer()

                    Text("Wasted: \(appState.formatBytes(group.wastedBytes))")
                        .font(ReclaimTypography.bodyStrong.monospacedDigit())
                        .foregroundStyle(.orange)
                }

                Divider().opacity(0.45)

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

                        VStack(alignment: .leading, spacing: 2) {
                            Text(URL(fileURLWithPath: path).lastPathComponent)
                                .font(ReclaimTypography.bodyMedium)
                            Text(path)
                                .font(ReclaimTypography.secondaryMono)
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
                    .reclaimRowSurface()
                }
            }
        }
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
            ReclaimControlBar {
                HStack(spacing: 12) {
                    Text("\(allIDs.count) item\(allIDs.count == 1 ? "" : "s") • \(appState.formatBytes(summary?.totalBytes ?? 0)) total")
                        .font(ReclaimTypography.secondary.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Spacer()

                    ReclaimSearchField(placeholder: "Filter items…", text: $searchText, width: 210)

                    Button {
                        stageCheckedNodes(in: tree)
                    } label: {
                        Label("Add Selected (\(appState.formatBytes(selectedBytes)))", systemImage: "basket.fill")
                    }
                    .buttonStyle(.reclaimPrimary)
                    .controlSize(.small)
                    .disabled(checkedNodeIDs.isEmpty)
                }
            }

            if filteredIDs.isEmpty {
                ReclaimPageScrollView {
                    if let hint = categoryGuidance {
                        ReclaimBanner(
                            icon: category.systemImage,
                            tint: .blue,
                            title: category.displayTitle,
                            message: hint
                        )
                    }
                    ContentUnavailableView(
                        "Nothing Found in \(category.displayTitle)",
                        systemImage: category.systemImage,
                        description: Text("No matching items were found in the current scan.")
                    )
                    .padding(.top, 40)
                }
            } else {
                ReclaimPageScrollView {
                    if let hint = categoryGuidance {
                        ReclaimBanner(
                            icon: category.systemImage,
                            tint: .blue,
                            title: category.displayTitle,
                            message: hint
                        ) {
                            HStack(spacing: 8) {
                                Button("Select All") {
                                    checkedNodeIDs.formUnion(filteredIDs)
                                }
                                .buttonStyle(.reclaimSecondary)
                                .controlSize(.small)
                                Button("Clear") {
                                    checkedNodeIDs.removeAll()
                                }
                                .buttonStyle(.reclaimSecondary)
                                .controlSize(.small)
                                .disabled(checkedNodeIDs.isEmpty)
                            }
                        }
                    }

                    ReclaimSectionCard(
                        icon: category.systemImage,
                        tint: .accentColor,
                        title: "\(filteredIDs.count) Item\(filteredIDs.count == 1 ? "" : "s")",
                        subtitle: filteredIDs.count > 500 ? "Showing top 500 matches by size." : nil
                    ) {
                        LazyVStack(spacing: 8) {
                            ForEach(filteredIDs.prefix(500), id: \.self) { nodeID in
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
                                                .font(ReclaimTypography.bodyMedium)
                                                .lineLimit(1)
                                            Text(path)
                                                .font(ReclaimTypography.secondaryMono)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }

                                        Spacer()

                                        Text(appState.formatBytes(node.allocatedSize))
                                            .font(ReclaimTypography.bodyNumeric)
                                            .foregroundStyle(.secondary)

                                        if path.lowercased().hasSuffix(".app") {
                                            Button("Uninstall…") {
                                                appState.openInPage(.appUninstall(path))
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
                                    .reclaimRowSurface()
                                }
                            }
                        }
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
                appState.openInPage(.appUninstall(path))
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
            if let cgImage = await QuickLookThumbnailLoader.loadCGImage(
                at: path,
                pixelSize: CGSize(width: 96, height: 96),
                representationTypes: .thumbnail
            ) {
                thumbnail = NSImage(cgImage: cgImage, size: NSSize(width: 48, height: 48))
            }
        }
    }
}
