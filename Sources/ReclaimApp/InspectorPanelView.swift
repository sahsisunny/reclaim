import AppKit
import PlatformAbstraction
import QuickLookThumbnailing
import QuickLookUI
import RulesEngine
import ScannerCore
import ReclaimPlatformMacOS
import SwiftUI

// MARK: - Native Quick Look Panel Coordinator

@MainActor
final class QuickLookCoordinator: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookCoordinator()

    private var previewURL: URL?

    var isVisible: Bool {
        QLPreviewPanel.sharedPreviewPanelExists() && (QLPreviewPanel.shared()?.isVisible ?? false)
    }

    func togglePreview(for path: String?) {
        guard let path, !path.isEmpty else { return }
        if isVisible {
            QLPreviewPanel.shared()?.orderOut(nil)
        } else {
            openPreview(for: path)
        }
    }

    func openPreview(for path: String) {
        previewURL = URL(fileURLWithPath: path)
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func updatePreview(for path: String) {
        previewURL = URL(fileURLWithPath: path)
        guard QLPreviewPanel.sharedPreviewPanelExists(),
              let panel = QLPreviewPanel.shared(),
              panel.isVisible else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated {
            previewURL == nil ? 0 : 1
        }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated {
            previewURL as NSURL?
        }
    }
}

// MARK: - Inspector Panel View

struct InspectorPanelView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    @State private var pathExplanation: PathExplanation?
    @State private var isExplainingPath: Bool = false

    private var selectedID: NodeID {
        appState.selectedNodeID
    }

    private var tree: ScanTree? {
        appState.activeTree
    }

    private var selectedNode: ScanNode? {
        guard let tree, selectedID != invalidNodeID else { return nil }
        return tree.node(id: selectedID)
    }

    var body: some View {
        Group {
            if let tree, let node = selectedNode, selectedID != invalidNodeID {
                inspectorContent(tree: tree, nodeID: selectedID, node: node)
            } else {
                ContentUnavailableView(
                    "No Item Selected",
                    systemImage: "sidebar.right",
                    description: Text("Select a file or folder in the visualization or list to inspect its details.")
                )
            }
        }
        .frame(minWidth: 270, idealWidth: 300, maxWidth: 340)
        .background(.background)
    }

    private func inspectorContent(tree: ScanTree, nodeID: NodeID, node: ScanNode) -> some View {
        let path = tree.path(of: nodeID)
        let name = nodeID == tree.rootID
            ? (path == "/" ? "Macintosh HD" : (URL(fileURLWithPath: path).lastPathComponent.isEmpty ? path : URL(fileURLWithPath: path).lastPathComponent))
            : tree.name(of: nodeID)
        let parentSize = appState.parentAllocatedSize
        let pct = parentSize > 0 ? (Double(node.allocatedSize) / Double(parentSize)) * 100.0 : 0
        let rule = appState.explainRule(for: path)
        let ownerApp = rule?.ownerAppHint ?? appState.ownerApp(for: path)
        let isAppBundle = path.lowercased().hasSuffix(".app")

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header with Quick Look thumbnail
                HStack(alignment: .top, spacing: 12) {
                    QuickLookThumbnailImage(path: path)
                        .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(name)
                            .font(ReclaimTypography.sectionTitle)
                            .lineLimit(2)
                        Label(node.kind.displayName, systemImage: node.kind.systemImage)
                            .font(ReclaimTypography.secondary.weight(.medium))
                            .foregroundStyle(ReclaimPalette.color(for: node.kind, mode: appState.colorPalette))
                        Text(appState.formatBytes(node.allocatedSize))
                            .font(ReclaimTypography.displayTitle.bold().monospacedDigit())
                    }
                }

                // Badges
                badgesRow(node: node)

                Divider()

                // Size & Metadata Grid
                VStack(alignment: .leading, spacing: 8) {
                    metaRow(icon: "internaldrive", "Allocated Size", value: node.isCloudPlaceholder ? "0 bytes local" : appState.formatBytes(node.allocatedSize))
                    metaRow(icon: "doc", "Logical Size", value: appState.formatBytes(node.logicalSize))
                    metaRow(icon: "chart.pie", "% of Parent", value: String(format: "%.1f%%", pct))
                    if node.isDirectory {
                        metaRow(icon: "number", "Items", value: node.itemCount.formatted())
                    }
                    metaRow(icon: "calendar", "Modified", value: node.modificationTime > 0 ? node.modificationDate.formatted(date: .abbreviated, time: .shortened) : "—")
                    metaRow(icon: "clock", "Last Opened", value: node.lastAccessTime > 0 ? node.lastAccessDate.formatted(date: .abbreviated, time: .shortened) : "—")
                    if let ownerApp, !ownerApp.isEmpty {
                        metaRow(icon: "app.badge", "Owner App", value: ownerApp)
                    }
                }

                // Full Path
                VStack(alignment: .leading, spacing: 4) {
                    Text("Full Path")
                        .font(ReclaimTypography.secondary.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(path)
                        .font(ReclaimTypography.secondaryMono)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                }

                // Why is this here? (Local Knowledge Base + Rule Catalog + On-Device AI)
                whyIsThisHereCard(
                    path: path,
                    name: name,
                    node: node,
                    rule: rule,
                    ownerApp: ownerApp
                )

                Divider()

                // Actions
                VStack(spacing: 8) {
                    if isAppBundle {
                        Button {
                            appState.openInPage(.appUninstall(path))
                        } label: {
                            Label("Uninstall & Check Leftovers…", systemImage: "trash.circle")
                        }
                        .buttonStyle(.reclaimPrimary(tint: .orange, fullWidth: true))
                    } else {
                        Button {
                            appState.addToCollector(nodeID: nodeID)
                        } label: {
                            Label(appState.l("Add to Collector"), systemImage: "basket.fill")
                        }
                        .buttonStyle(.reclaimPrimary(fullWidth: true))
                        .disabled(nodeID == tree.rootID)
                    }

                    if node.isDirectory && !node.isSymlink {
                        Button {
                            openWindow(id: "main", value: appState.shared.makeNewWindowContext(initialPath: path, autoScan: true))
                        } label: {
                            Label(appState.l("Open in New Window"), systemImage: "macwindow.badge.plus")
                        }
                        .buttonStyle(.reclaimSecondary(fullWidth: true))
                    }

                    HStack(spacing: 8) {
                        Button {
                            QuickLookCoordinator.shared.openPreview(for: path)
                        } label: {
                            Label("Quick Look", systemImage: "eye")
                        }
                        .buttonStyle(.reclaimSecondary(fullWidth: true))

                        Button {
                            appState.permissionsProvider.revealInFileBrowser(path: path)
                        } label: {
                            Label("Finder", systemImage: "folder")
                        }
                        .buttonStyle(.reclaimSecondary(fullWidth: true))
                    }

                    HStack(spacing: 8) {
                        Button {
                            appState.permissionsProvider.openItem(path: path)
                        } label: {
                            Label("Open", systemImage: "arrow.up.forward.app")
                        }
                        .buttonStyle(.reclaimSecondary(fullWidth: true))

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(path, forType: .string)
                            appState.showToast("Copied path")
                        } label: {
                            Label("Copy Path", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.reclaimSecondary(fullWidth: true))
                    }

                    Button {
                        appState.permissionsProvider.openInTerminal(path: path)
                    } label: {
                        Label("Open in Terminal", systemImage: "terminal")
                    }
                    .buttonStyle(.reclaimSecondary(fullWidth: true))
                }
            }
            .padding(16)
        }
        .task(id: path) {
            isExplainingPath = false
            let baseline = await LocalPathExplainer().explain(
                path: path,
                itemName: name,
                allocatedSizeBytes: node.allocatedSize,
                isDirectory: node.isDirectory,
                matchedRule: rule,
                ownerApp: ownerApp,
                aiProvider: nil
            )
            pathExplanation = baseline
        }
    }

    private func whyIsThisHereCard(
        path: String,
        name: String,
        node: ScanNode,
        rule: CleanupRule?,
        ownerApp: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(appState.l("Why is this here?"))
                    .font(ReclaimTypography.secondary.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let rule {
                    Text("\(rule.riskLevel.badgeSymbol) \(appState.localizedRiskName(rule.riskLevel))")
                        .font(.caption.weight(.semibold))
                }
            }

            if let explanation = pathExplanation {
                HStack(spacing: 6) {
                    Text(explanation.title)
                        .font(ReclaimTypography.sectionTitle)
                    Spacer(minLength: 4)
                    explanationSourceBadge(explanation.source)
                }

                Text(explanation.summary)
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !explanation.safetyNote.isEmpty {
                    Text(explanation.safetyNote)
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Analyze this path locally using Reclaim’s rule catalog, knowledge base, or on-device AI.")
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button {
                    explainPathWithOnDeviceAI(
                        path: path,
                        name: name,
                        node: node,
                        rule: rule,
                        ownerApp: ownerApp
                    )
                } label: {
                    if isExplainingPath {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text("Explaining…")
                        }
                    } else {
                        Label(appState.l("Explain Path"), systemImage: "sparkles")
                    }
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
                .disabled(isExplainingPath)

                Spacer()

                Text(appState.shared.aiExplainer.isAvailable ? "On-device AI ready" : "Offline KB")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
    }

    private func explanationSourceBadge(_ source: ExplanationSource) -> some View {
        let (label, color): (String, Color) = switch source {
        case .onDeviceAI: ("On-Device AI", .purple)
        case .ruleCatalog: ("Rule Catalog", .green)
        case .localKnowledgeBase: ("Knowledge Base", .blue)
        }
        return Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func explainPathWithOnDeviceAI(
        path: String,
        name: String,
        node: ScanNode,
        rule: CleanupRule?,
        ownerApp: String?
    ) {
        isExplainingPath = true
        let ai = appState.shared.aiExplainer
        Task {
            let result = await LocalPathExplainer().explain(
                path: path,
                itemName: name,
                allocatedSizeBytes: node.allocatedSize,
                isDirectory: node.isDirectory,
                matchedRule: rule,
                ownerApp: ownerApp,
                aiProvider: ai
            )
            await MainActor.run {
                self.pathExplanation = result
                self.isExplainingPath = false
            }
        }
    }

    @ViewBuilder
    private func badgesRow(node: ScanNode) -> some View {
        let badges = buildBadges(for: node)
        if !badges.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(badges, id: \.title) { badge in
                    Label(badge.title, systemImage: badge.icon)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(badge.color)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(badge.color.opacity(0.14), in: Capsule())
                }
            }
        }
    }

    private func buildBadges(for node: ScanNode) -> [(title: String, icon: String, color: Color)] {
        var list: [(String, String, Color)] = []
        if node.isCloudPlaceholder {
            list.append(("0 bytes local", "icloud", .blue))
        }
        if node.isCloneOrSparse {
            list.append(("Shared/Clone (approx.)", "square.on.square", .purple))
        }
        if node.isPackage {
            list.append(("Package", "shippingbox", .indigo))
        }
        if node.isSymlink {
            list.append(("Symlink", "link", .teal))
        }
        if node.isHidden {
            list.append(("Hidden", "eye.slash", .secondary))
        }
        if node.isUnreadable {
            list.append(("Unreadable", "lock", .orange))
        }
        return list
    }

    private func metaRow(icon: String, _ label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(ReclaimTypography.secondary)
                .foregroundStyle(.tertiary)
                .frame(width: 16)
            Text(label)
                .font(ReclaimTypography.secondary)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(ReclaimTypography.secondary.monospacedDigit())
                .textSelection(.enabled)
        }
    }
}

private struct QuickLookThumbnailImage: View {
    let path: String
    @State private var thumbnail: NSImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .scaledToFit()
            }
        }
        .task(id: path) {
            thumbnail = nil
            if let cgImage = await QuickLookThumbnailLoader.loadCGImage(
                at: path,
                pixelSize: CGSize(width: 112, height: 112),
                representationTypes: .all
            ) {
                thumbnail = NSImage(cgImage: cgImage, size: NSSize(width: 56, height: 56))
            }
        }
    }
}

enum QuickLookThumbnailLoader {
    /// Generates a Quick Look thumbnail without sending `QLThumbnailRepresentation` across actors (required on macOS 15 SDK).
    static func loadCGImage(
        at path: String,
        pixelSize: CGSize,
        representationTypes: QLThumbnailGenerator.Request.RepresentationTypes
    ) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let request = QLThumbnailGenerator.Request(
                fileAt: URL(fileURLWithPath: path),
                size: pixelSize,
                scale: 2.0,
                representationTypes: representationTypes
            )
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                continuation.resume(returning: rep?.cgImage)
            }
        }
    }
}
