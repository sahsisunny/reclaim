import AppKit
import PlatformAbstraction
import ScannerCore
import SwiftUI

struct TreemapView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    let tree: ScanTree
    let rootID: NodeID

    @State private var rects: [TreemapRect] = []
    @State private var folderColorIndexMap: [NodeID: Int] = [:]
    @State private var hoveredRect: TreemapRect?
    @State private var pointerLocation: CGPoint = .zero
    @State private var canvasSize: CGSize = .zero

    private var parentSize: UInt64 {
        tree.node(id: rootID)?.allocatedSize ?? tree.totalAllocatedSize
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                Canvas { context, drawSize in
                    drawTreemap(context: &context, size: drawSize)
                }

                if let hovered = hoveredRect {
                    hoverTooltip(for: hovered)
                        .position(clampedTooltipPosition(near: pointerLocation, in: size))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    pointerLocation = location
                    hoveredRect = hitTest(at: location)
                    appState.hoveredNodeID = hoveredRect?.id ?? invalidNodeID
                case .ended:
                    hoveredRect = nil
                    appState.hoveredNodeID = invalidNodeID
                }
            }
            .gesture(
                SpatialTapGesture(count: 2)
                    .onEnded { value in
                        handleTap(at: value.location, isDoubleClick: true)
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture(count: 1)
                    .onEnded { value in
                        handleTap(at: value.location, isDoubleClick: false)
                    }
            )
            .contextMenu {
                if let targetID = hoveredRect?.id ?? (appState.selectedNodeID != invalidNodeID ? appState.selectedNodeID : nil) {
                    contextMenuItems(for: targetID)
                }
            }
            .onChange(of: size, initial: true) { _, newSize in
                canvasSize = newSize
            }
            .task(id: layoutTaskKey(for: size)) {
                await recomputeLayout(size: size)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Disk usage treemap")
            .overlay {
                // Invisible VoiceOver-accessible list of top rects
                VStack(spacing: 0) {
                    ForEach(rects.filter { $0.depth == 1 }.prefix(20)) { rect in
                        Button(rect.label) {
                            appState.selectNode(rect.id)
                        }
                        .accessibilityLabel("\(rect.label), \(appState.formatBytes(rect.allocatedSize))")
                        .frame(width: 1, height: 1)
                        .opacity(0.001)
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func layoutTaskKey(for size: CGSize) -> String {
        "\(tree.scannedAt.timeIntervalSince1970)-\(tree.nodeCount)-\(rootID)-\(Int(size.width))x\(Int(size.height))"
    }

    private func recomputeLayout(size: CGSize) async {
        let w = Double(max(1, size.width - 16))
        let h = Double(max(1, size.height - 16))
        let offsetX = 8.0
        let offsetY = 8.0

        let (computed, folderMap) = await Task.detached(priority: .userInitiated) {
            let raw = SquarifiedTreemapLayout.compute(
                tree: tree,
                rootID: rootID,
                width: w,
                height: h,
                maxDepth: 2,
                maxItems: 400
            )
            let shifted = raw.map { rect in
                TreemapRect(
                    id: rect.id,
                    x: rect.x + offsetX,
                    y: rect.y + offsetY,
                    width: rect.width,
                    height: rect.height,
                    depth: rect.depth,
                    kind: rect.kind,
                    allocatedSize: rect.allocatedSize,
                    modificationTime: rect.modificationTime,
                    label: rect.label
                )
            }

            var topIndexByID: [NodeID: Int] = [:]
            var nextIdx = 0
            for rect in shifted where rect.depth == 1 {
                topIndexByID[rect.id] = nextIdx
                nextIdx += 1
            }
            for rect in shifted where rect.depth > 1 {
                if let parentID = tree.node(id: rect.id)?.parent, let idx = topIndexByID[parentID] {
                    topIndexByID[rect.id] = idx
                }
            }
            return (shifted, topIndexByID)
        }.value

        self.rects = computed
        self.folderColorIndexMap = folderMap
    }

    // MARK: - Drawing

    private func drawTreemap(context: inout GraphicsContext, size: CGSize) {
        let selectedID = appState.selectedNodeID
        let hoveredID = hoveredRect?.id
        let referenceDate = tree.scannedAt

        // Draw depth 1 first, then depth 2 nested inside with subtle insets.
        let ordered = rects.sorted { $0.depth < $1.depth }

        for rect in ordered {
            let inset: Double = rect.depth == 1 ? 1.0 : 2.0
            let drawW = rect.width - inset * 2
            let drawH = rect.height - inset * 2
            guard drawW > 1, drawH > 1 else { continue }

            let cgRect = CGRect(x: rect.x + inset, y: rect.y + inset, width: drawW, height: drawH)
            let rounded = Path(roundedRect: cgRect, cornerRadius: rect.depth == 1 ? 4 : 3)

            let baseColor = fillColor(for: rect, referenceDate: referenceDate)
            let isSelected = rect.id == selectedID
            let isHovered = rect.id == hoveredID

            let opacity = rect.depth == 1 ? (isHovered ? 0.92 : 0.80) : (isHovered ? 1.0 : 0.88)
            context.fill(rounded, with: .color(baseColor.opacity(opacity)))

            if isSelected {
                context.stroke(rounded, with: .color(.primary), lineWidth: 2.2)
            } else if isHovered {
                context.stroke(rounded, with: .color(.white.opacity(0.92)), lineWidth: 1.6)
            } else {
                context.stroke(
                    rounded,
                    with: .color(Color(nsColor: .windowBackgroundColor).opacity(0.75)),
                    lineWidth: rect.depth == 1 ? 1.5 : 0.8
                )
            }

            // Draw fitted text label inside sufficiently large leaf/top rectangles
            let isLeafInLayout = rect.depth == 2 || !(tree.node(id: rect.id)?.isDirectory ?? false) || (tree.node(id: rect.id)?.firstChild == invalidNodeID)
            if isLeafInLayout && drawW >= 54 && drawH >= 24 {
                let titleText = Text(rect.label)
                    .font(.system(size: drawW > 120 ? 11 : 10, weight: .semibold))
                    .foregroundStyle(.white)

                let textRect = cgRect.insetBy(dx: 5, dy: 4)
                context.drawLayer { layer in
                    layer.clip(to: Path(textRect))
                    layer.draw(titleText, at: CGPoint(x: textRect.minX, y: textRect.minY), anchor: .topLeading)

                    if drawH >= 40 && drawW >= 72 {
                        let sizeText = Text(appState.formatBytes(rect.allocatedSize))
                            .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.88))
                        layer.draw(sizeText, at: CGPoint(x: textRect.minX, y: textRect.minY + 14), anchor: .topLeading)
                    }
                }
            }
        }
    }

    private func fillColor(for rect: TreemapRect, referenceDate: Date) -> Color {
        switch appState.treemapColorMode {
        case .kind:
            return ReclaimPalette.color(for: rect.kind, mode: appState.colorPalette)
        case .age:
            return ReclaimPalette.color(forAgeTimestamp: rect.modificationTime, referenceDate: referenceDate, mode: appState.colorPalette)
        case .folder:
            let idx = folderColorIndexMap[rect.id] ?? Int(rect.id)
            return ReclaimPalette.color(forFolderIndex: idx, mode: appState.colorPalette)
        }
    }

    // MARK: - Hit Testing & Interactions

    private func hitTest(at point: CGPoint) -> TreemapRect? {
        // Prefer deepest nested rect containing point
        for rect in rects.reversed() {
            if point.x >= rect.x && point.x <= rect.x + rect.width &&
               point.y >= rect.y && point.y <= rect.y + rect.height {
                return rect
            }
        }
        return nil
    }

    private func handleTap(at point: CGPoint, isDoubleClick: Bool) {
        guard let hit = hitTest(at: point) else { return }
        if isDoubleClick {
            if tree.node(id: hit.id)?.isDirectory == true {
                appState.drillInto(hit.id)
            } else {
                appState.selectNode(hit.id)
                appState.toggleQuickLookForSelection()
            }
        } else {
            appState.selectNode(hit.id)
        }
    }

    private func hoverTooltip(for rect: TreemapRect) -> some View {
        let pct = parentSize > 0 ? (Double(rect.allocatedSize) / Double(parentSize)) * 100.0 : 0
        return VStack(alignment: .leading, spacing: 3) {
            Text(rect.label)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text("\(appState.formatBytes(rect.allocatedSize)) • \(String(format: "%.1f%%", pct)) • \(rect.kind.displayName)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            if tree.node(id: rect.id)?.isDirectory == true {
                Text("Double-click to drill in")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary, lineWidth: 1))
        .shadow(radius: 4, y: 2)
    }

    @ViewBuilder
    private func contextMenuItems(for nodeID: NodeID) -> some View {
        let path = tree.path(of: nodeID)
        let isDir = tree.node(id: nodeID)?.isDirectory == true

        if isDir {
            Button("Open Folder in Reclaim") {
                appState.drillInto(nodeID)
            }
            Button(appState.l("Open in New Window")) {
                openWindow(id: "main", value: appState.shared.makeNewWindowContext(initialPath: path, autoScan: true))
            }
        }
        Button("Quick Look") {
            appState.selectNode(nodeID)
            QuickLookCoordinator.shared.openPreview(for: path)
        }
        Button("Reveal in Finder") {
            appState.permissionsProvider.revealInFileBrowser(path: path)
        }
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(path, forType: .string)
        }
        Divider()
        if path.lowercased().hasSuffix(".app") {
            Button("Uninstall & Check Leftovers…") {
                appState.appUninstallTargetPath = path
            }
        } else {
            Button("Add to Collector") {
                appState.addToCollector(nodeID: nodeID)
            }
        }
    }

    private func clampedTooltipPosition(near point: CGPoint, in size: CGSize) -> CGPoint {
        let x = min(max(115, point.x + 14), max(115, size.width - 115))
        let y = min(max(36, point.y - 34), max(36, size.height - 36))
        return CGPoint(x: x, y: y)
    }
}
