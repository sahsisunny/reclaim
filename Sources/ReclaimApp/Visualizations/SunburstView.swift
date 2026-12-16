import AppKit
import PlatformAbstraction
import ScannerCore
import SwiftUI

struct SunburstView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    let tree: ScanTree
    let rootID: NodeID

    @State private var slices: [SunburstSlice] = []
    @State private var hoveredSlice: SunburstSlice?
    @State private var pointerLocation: CGPoint = .zero
    @State private var centerHovered: Bool = false

    private var rootNode: ScanNode? {
        tree.node(id: rootID)
    }

    private var rootTitle: String {
        if rootID == tree.rootID {
            let p = tree.rootPath
            return p == "/" ? "Macintosh HD" : (URL(fileURLWithPath: p).lastPathComponent.isEmpty ? p : URL(fileURLWithPath: p).lastPathComponent)
        }
        return tree.name(of: rootID)
    }

    private var rootAllocatedBytes: UInt64 {
        rootNode?.allocatedSize ?? tree.totalAllocatedSize
    }

    private var topLevelSlices: [SunburstSlice] {
        slices.filter { $0.depth == 1 }
    }

    var body: some View {
        HStack(spacing: 0) {
            GeometryReader { geo in
                let size = geo.size
                let diameter = max(160, min(size.width, size.height) - 48)
                let outerRadius = diameter / 2.0
                let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)

                ZStack {
                    Canvas { context, _ in
                        drawSunburst(context: &context, center: center, outerRadius: outerRadius)
                    }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: rootID)

                    // Center hub button (displays current folder & navigates up on click)
                    centerHub(outerRadius: outerRadius)
                        .position(center)

                    // Floating hover tooltip
                    if let hovered = hoveredSlice {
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
                        updateHover(at: location, center: center, outerRadius: outerRadius)
                    case .ended:
                        hoveredSlice = nil
                        centerHovered = false
                        appState.hoveredNodeID = invalidNodeID
                    }
                }
                .gesture(
                    SpatialTapGesture(count: 2)
                        .onEnded { value in
                            handleTap(at: value.location, center: center, outerRadius: outerRadius, isDoubleClick: true)
                        }
                )
                .simultaneousGesture(
                    SpatialTapGesture(count: 1)
                        .onEnded { value in
                            handleTap(at: value.location, center: center, outerRadius: outerRadius, isDoubleClick: false)
                        }
                )
                .contextMenu {
                    if let targetID = hoveredSlice?.nodeID ?? (appState.selectedNodeID != invalidNodeID ? appState.selectedNodeID : nil) {
                        sliceContextMenu(nodeID: targetID)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Side legend + VoiceOver-accessible top-level breakdown
            ringSummarySidebar
                .frame(width: 240)
        }
        .task(id: "\(tree.scannedAt.timeIntervalSince1970)-\(tree.nodeCount)-\(rootID)") {
            let computed = await Task.detached(priority: .userInitiated) {
                SunburstLayout.compute(tree: tree, rootID: rootID, maxDepth: 4, minAngleRadians: 0.025)
            }.value
            self.slices = computed
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Disk usage sunburst chart for \(rootTitle)")
    }

    // MARK: - Canvas Drawing

    private func drawSunburst(context: inout GraphicsContext, center: CGPoint, outerRadius: Double) {
        let selectedID = appState.selectedNodeID
        let hoveredID = hoveredSlice?.id

        for slice in slices {
            let rInner = slice.innerRadius * outerRadius
            let rOuter = slice.outerRadius * outerRadius
            guard rOuter > rInner else { continue }

            var path = Path()
            path.addArc(
                center: center,
                radius: rOuter,
                startAngle: Angle(radians: slice.startAngle),
                endAngle: Angle(radians: slice.endAngle),
                clockwise: false
            )
            path.addArc(
                center: center,
                radius: rInner,
                startAngle: Angle(radians: slice.endAngle),
                endAngle: Angle(radians: slice.startAngle),
                clockwise: true
            )
            path.closeSubpath()

            let isHovered = hoveredID == slice.id
            let isSelected = slice.nodeID != nil && slice.nodeID == selectedID

            let baseColor: Color
            if slice.isAggregate {
                baseColor = Color.secondary.opacity(0.32)
            } else {
                let kindColor = ReclaimPalette.color(for: slice.kind, mode: appState.colorPalette)
                let depthOpacity = max(0.55, 1.0 - Double(slice.depth - 1) * 0.13)
                baseColor = kindColor.opacity(depthOpacity)
            }

            let fillColor = isHovered ? baseColor.opacity(1.0) : baseColor
            context.fill(path, with: .color(fillColor))

            if isSelected {
                context.stroke(path, with: .color(Color.primary), lineWidth: 2.2)
            } else if isHovered {
                context.stroke(path, with: .color(Color.white.opacity(0.9)), lineWidth: 1.8)
            } else {
                context.stroke(path, with: .color(Color(nsColor: .windowBackgroundColor).opacity(0.85)), lineWidth: 1.0)
            }
        }
    }

    // MARK: - Subviews

    private func centerHub(outerRadius: Double) -> some View {
        let hubDiameter = max(68, outerRadius * 0.38 * 2)
        return Button {
            appState.navigateUp()
        } label: {
            VStack(spacing: 3) {
                if appState.canNavigateUp {
                    Image(systemName: centerHovered ? "arrow.up.circle.fill" : "arrow.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(rootTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(appState.formatBytes(rootAllocatedBytes))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(8)
            .frame(width: hubDiameter, height: hubDiameter)
            .background(
                Circle()
                    .fill(centerHovered && appState.canNavigateUp ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                Circle()
                    .strokeBorder(.quaternary, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!appState.canNavigateUp)
        .accessibilityLabel(appState.canNavigateUp ? "Go up from \(rootTitle), \(appState.formatBytes(rootAllocatedBytes))" : "\(rootTitle), \(appState.formatBytes(rootAllocatedBytes))")
        .help(appState.canNavigateUp ? "Click center to go to enclosing folder" : rootTitle)
    }

    private func hoverTooltip(for slice: SunburstSlice) -> some View {
        let percent = rootAllocatedBytes > 0
            ? (Double(slice.allocatedSize) / Double(rootAllocatedBytes)) * 100.0
            : 0
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(slice.isAggregate ? Color.secondary : ReclaimPalette.color(for: slice.kind, mode: appState.colorPalette))
                    .frame(width: 8, height: 8)
                Text(slice.label)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            Text("\(appState.formatBytes(slice.allocatedSize)) • \(String(format: "%.1f%%", percent)) of \(rootTitle)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            if slice.isAggregate {
                Text("Multiple smaller items grouped")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if let nid = slice.nodeID, tree.node(id: nid)?.isDirectory == true {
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

    private var ringSummarySidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Top Items in \(rootTitle)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.top, 12)

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(topLevelSlices) { slice in
                        let isSelected = slice.nodeID != nil && slice.nodeID == appState.selectedNodeID
                        let pct = rootAllocatedBytes > 0
                            ? (Double(slice.allocatedSize) / Double(rootAllocatedBytes)) * 100.0
                            : 0

                        Button {
                            if let nid = slice.nodeID {
                                if appState.selectedNodeID == nid, tree.node(id: nid)?.isDirectory == true {
                                    appState.drillInto(nid)
                                } else {
                                    appState.selectNode(nid)
                                }
                            } else {
                                appState.viewMode = .list
                            }
                        } label: {
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(slice.isAggregate ? Color.secondary.opacity(0.4) : ReclaimPalette.color(for: slice.kind, mode: appState.colorPalette))
                                    .frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(slice.label)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                    Text("\(appState.formatBytes(slice.allocatedSize)) (\(String(format: "%.1f%%", pct)))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let nid = slice.nodeID, tree.node(id: nid)?.isDirectory == true {
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                isSelected ? Color.accentColor.opacity(0.14) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(slice.label), \(appState.formatBytes(slice.allocatedSize)), \(String(format: "%.1f", pct)) percent")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
        }
        .background(.quaternary.opacity(0.2))
        .overlay(alignment: .leading) {
            Divider()
        }
    }

    // MARK: - Hit Testing & Interactions

    private func updateHover(at location: CGPoint, center: CGPoint, outerRadius: Double) {
        let dx = location.x - center.x
        let dy = location.y - center.y
        let normRadius = hypot(dx, dy) / max(1, outerRadius)
        if normRadius < 0.2 {
            hoveredSlice = nil
            centerHovered = true
            appState.hoveredNodeID = invalidNodeID
            return
        }
        centerHovered = false
        let angle = atan2(dy, dx)
        let hit = SunburstLayout.hitTest(slices: slices, angle: angle, radius: normRadius)
        hoveredSlice = hit
        appState.hoveredNodeID = hit?.nodeID ?? invalidNodeID
    }

    private func handleTap(at location: CGPoint, center: CGPoint, outerRadius: Double, isDoubleClick: Bool) {
        let dx = location.x - center.x
        let dy = location.y - center.y
        let normRadius = hypot(dx, dy) / max(1, outerRadius)
        if normRadius < 0.2 {
            if appState.canNavigateUp {
                appState.navigateUp()
            }
            return
        }
        let angle = atan2(dy, dx)
        guard let hit = SunburstLayout.hitTest(slices: slices, angle: angle, radius: normRadius) else {
            return
        }
        guard let nid = hit.nodeID else {
            // Aggregate wedge -> switch to list view to inspect smaller items
            if isDoubleClick {
                appState.viewMode = .list
            }
            return
        }

        if isDoubleClick {
            if tree.node(id: nid)?.isDirectory == true {
                appState.drillInto(nid)
            } else {
                appState.selectNode(nid)
                appState.toggleQuickLookForSelection()
            }
        } else {
            appState.selectNode(nid)
        }
    }

    @ViewBuilder
    private func sliceContextMenu(nodeID: NodeID) -> some View {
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
        let x = min(max(110, point.x + 16), max(110, size.width - 110))
        let y = min(max(36, point.y - 36), max(36, size.height - 36))
        return CGPoint(x: x, y: y)
    }
}
