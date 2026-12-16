import ScannerCore
import Snapshots
import SwiftUI

struct SnapshotsHistoryView: View {
    @Environment(AppState.self) private var appState
    let initialFocusCompare: Bool

    @State private var selectedTab: HistoryTab = .savedAndTimeline
    @State private var customTitle: String = ""
    @State private var timelineDays: Int = 30
    @State private var timelinePoints: [TimelinePoint] = []

    @State private var olderID: UUID?
    @State private var newerID: UUID?
    @State private var diffSummary: ScanDiffSummary?
    @State private var isComparing: Bool = false
    @State private var diffFilter: DiffFilter = .all

    enum HistoryTab: String, CaseIterable, Identifiable {
        case savedAndTimeline = "Saved Scans & Timeline"
        case compare = "Compare Two Scans"

        var id: String { rawValue }
    }

    enum DiffFilter: String, CaseIterable, Identifiable {
        case all = "All Changes"
        case growth = "Growth Only"
        case reduction = "Reductions Only"

        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if selectedTab == .savedAndTimeline {
                savedAndTimelineView
            } else {
                compareScansView
            }
        }
        .onAppear {
            selectedTab = initialFocusCompare ? .compare : .savedAndTimeline
            seedCompareDefaults()
            Task { await loadTimeline() }
        }
        .onChange(of: initialFocusCompare) { _, newValue in
            selectedTab = newValue ? .compare : .savedAndTimeline
        }
        .onChange(of: appState.savedScans) { _, _ in
            seedCompareDefaults()
            Task { await loadTimeline() }
        }
        .onChange(of: timelineDays) { _, _ in
            Task { await loadTimeline() }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("History & Snapshots")
                    .font(.title2.bold())
                Text("\(appState.savedScans.count) saved snapshot\(appState.savedScans.count == 1 ? "" : "s") stored locally")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Tab", selection: $selectedTab) {
                ForEach(HistoryTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 340)

            Menu("Export") {
                Button("Export Active Scan as CSV…") {
                    appState.exportCurrentScanCSV()
                }
                .disabled(appState.scanTree == nil)

                Button("Export Active Scan as JSON…") {
                    appState.exportCurrentScanJSON()
                }
                .disabled(appState.scanTree == nil)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(18)
        .background(.bar)
    }

    // MARK: - Saved Scans & Timeline

    private var savedAndTimelineView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if appState.scanTree != nil {
                    saveCurrentCard
                }

                timelineCard

                savedScansListCard
            }
            .padding(22)
            .frame(maxWidth: 960)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var saveCurrentCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Save Current Scan as Snapshot")
                    .font(.headline)
                if let tree = appState.scanTree {
                    Text("\(tree.rootPath) • \(appState.formatBytes(tree.totalAllocatedSize)) • \(tree.nodeCount.formatted()) items")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            TextField("Optional snapshot title…", text: $customTitle)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
            Button {
                let title = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                appState.saveCurrentSnapshot(title: title.isEmpty ? nil : title)
                customTitle = ""
            } label: {
                Label("Save Snapshot", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.reclaimPrimary)
        }
        .padding(16)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 1))
    }

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Storage Timeline")
                    .font(.headline)
                Spacer()
                Picker("Range", selection: $timelineDays) {
                    Text("7 Days").tag(7)
                    Text("30 Days").tag(30)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                .controlSize(.small)
            }

            if timelinePoints.isEmpty {
                Text("Save two or more scans of the same volume or folder to track storage growth over time.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                TimelineCanvasChart(points: timelinePoints, unitStyle: appState.sizeUnitStyle)
                    .frame(height: 180)
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 1))
    }

    private var savedScansListCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Saved Scans")
                .font(.headline)

            if appState.savedScans.isEmpty {
                ContentUnavailableView(
                    "No Saved Snapshots Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Complete a scan and click “Save Snapshot” to preserve a baseline for future comparison.")
                )
                .frame(minHeight: 160)
            } else {
                ForEach(appState.savedScans) { meta in
                    HStack(spacing: 12) {
                        Image(systemName: "externaldrive.badge.timemachine")
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meta.title)
                                .font(.subheadline.weight(.semibold))
                            Text("\(meta.rootPath) • \(meta.scannedAt.formatted(date: .abbreviated, time: .shortened)) • \(meta.fileCount.formatted()) files, \(meta.directoryCount.formatted()) folders")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(appState.formatBytes(meta.totalAllocatedBytes))
                            .font(.callout.monospacedDigit().weight(.medium))

                        Button("Load in Explorer") {
                            appState.loadSnapshot(id: meta.id)
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)

                        Button(role: .destructive) {
                            appState.deleteSnapshot(id: meta.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.reclaimGhost)
                        .controlSize(.small)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    // MARK: - Compare Two Scans

    private var compareScansView: some View {
        VStack(spacing: 0) {
            if appState.savedScans.count < 2 {
                ContentUnavailableView(
                    "Need at Least Two Saved Scans",
                    systemImage: "arrow.left.arrow.right",
                    description: Text("Save at least two scan snapshots to inspect what grew, shrank, was added, or was removed.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 14) {
                    Picker("Older (Baseline)", selection: $olderID) {
                        ForEach(appState.savedScans) { meta in
                            Text("\(meta.title) — \(meta.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                                .tag(Optional(meta.id))
                        }
                    }

                    Image(systemName: "arrow.right")
                        .foregroundStyle(.secondary)

                    Picker("Newer", selection: $newerID) {
                        ForEach(appState.savedScans) { meta in
                            Text("\(meta.title) — \(meta.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                                .tag(Optional(meta.id))
                        }
                    }

                    Button {
                        runComparison()
                    } label: {
                        Label("Compare", systemImage: "arrow.left.arrow.right")
                    }
                    .buttonStyle(.reclaimPrimary)
                    .disabled(olderID == nil || newerID == nil || olderID == newerID || isComparing)
                }
                .padding(16)
                .background(.quaternary.opacity(0.25))

                Divider()

                if isComparing {
                    ProgressView("Comparing snapshots…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let diffSummary {
                    diffResultsView(diffSummary)
                } else {
                    ContentUnavailableView(
                        "Select Two Snapshots",
                        systemImage: "arrow.left.arrow.right",
                        description: Text("Choose an older baseline and a newer scan above, then click Compare.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func diffResultsView(_ summary: ScanDiffSummary) -> some View {
        let displayedEntries: [ScanDiffEntry] = {
            switch diffFilter {
            case .all: summary.entries.filter { $0.status != .unchanged }
            case .growth: summary.growthEntries
            case .reduction: summary.reductionEntries
            }
        }()

        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Net Storage Change")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(appState.formatSignedDelta(summary.netDeltaBytes))
                        .font(.title3.bold().monospacedDigit())
                        .foregroundStyle(summary.netDeltaBytes > 0 ? .orange : (summary.netDeltaBytes < 0 ? .green : .secondary))
                }

                Divider().frame(height: 30)

                Text("\(summary.growthEntries.count) grew/added • \(summary.reductionEntries.count) shrank/removed")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Spacer()

                Picker("Filter", selection: $diffFilter) {
                    ForEach(DiffFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 310)
                .controlSize(.small)
            }
            .padding(16)

            Divider()

            List(displayedEntries.prefix(400)) { entry in
                HStack(spacing: 10) {
                    statusBadge(entry.status)
                        .frame(width: 78, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Text(entry.path)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer()

                    Text("\(appState.formatBytes(entry.previousBytes)) → \(appState.formatBytes(entry.currentBytes))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Text(appState.formatSignedDelta(entry.deltaBytes))
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .foregroundStyle(entry.deltaBytes > 0 ? .orange : (entry.deltaBytes < 0 ? .green : .secondary))
                        .frame(width: 96, alignment: .trailing)
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func statusBadge(_ status: DiffStatus) -> some View {
        let color: Color
        switch status {
        case .added: color = .orange
        case .grew: color = .orange
        case .shrank: color = .green
        case .removed: color = .blue
        case .unchanged: color = .secondary
        }
        return Text(status.rawValue.capitalized)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    // MARK: - Actions

    private func loadTimeline() async {
        let root = appState.scanTree?.rootPath ?? appState.savedScans.first?.rootPath ?? appState.selectedVolumePath
        do {
            timelinePoints = try await appState.snapshotStore.timelinePoints(forRootPath: root, days: timelineDays)
        } catch {
            timelinePoints = []
        }
    }

    private func seedCompareDefaults() {
        let scans = appState.savedScans
        guard scans.count >= 2 else { return }
        if newerID == nil || !scans.contains(where: { $0.id == newerID }) {
            newerID = scans[0].id
        }
        if olderID == nil || !scans.contains(where: { $0.id == olderID }) || olderID == newerID {
            olderID = scans[1].id
        }
    }

    private func runComparison() {
        guard let olderID,
              let newerID,
              olderID != newerID,
              let olderMeta = appState.savedScans.first(where: { $0.id == olderID }),
              let newerMeta = appState.savedScans.first(where: { $0.id == newerID }) else { return }

        isComparing = true
        let store = appState.snapshotStore
        Task {
            do {
                let olderTree = try await store.loadTree(id: olderID)
                let newerTree = try await store.loadTree(id: newerID)
                let summary = await Task.detached(priority: .userInitiated) {
                    ScanComparator.compare(
                        older: olderTree,
                        olderMeta: olderMeta,
                        newer: newerTree,
                        newerMeta: newerMeta,
                        maxDepth: 3
                    )
                }.value
                await MainActor.run {
                    self.diffSummary = summary
                    self.isComparing = false
                }
            } catch {
                await MainActor.run {
                    self.isComparing = false
                    appState.showToast("Failed to compare snapshots: \(error.localizedDescription)")
                }
            }
        }
    }
}

private struct TimelineCanvasChart: View {
    let points: [TimelinePoint]
    let unitStyle: SizeUnitStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                guard !points.isEmpty else { return }
                let padLeft: CGFloat = 12
                let padRight: CGFloat = 12
                let padTop: CGFloat = 16
                let padBottom: CGFloat = 24
                let plotW = max(1, size.width - padLeft - padRight)
                let plotH = max(1, size.height - padTop - padBottom)

                let maxBytes = max(1, points.map(\.totalAllocatedBytes).max() ?? 1)
                let minBytes = points.map(\.totalAllocatedBytes).min() ?? 0
                let baseline = minBytes > 0 ? UInt64(Double(minBytes) * 0.85) : 0
                let span = max(1, Double(maxBytes - baseline))

                // Subtle horizontal guide lines
                for i in 0...2 {
                    let y = padTop + plotH * (CGFloat(i) / 2.0)
                    var guide = Path()
                    guide.move(to: CGPoint(x: padLeft, y: y))
                    guide.addLine(to: CGPoint(x: size.width - padRight, y: y))
                    context.stroke(guide, with: .color(.secondary.opacity(0.18)), lineWidth: 1)
                }

                let coords: [CGPoint] = points.enumerated().map { idx, pt in
                    let xFrac = points.count == 1 ? 0.5 : Double(idx) / Double(points.count - 1)
                    let yFrac = Double(pt.totalAllocatedBytes - baseline) / span
                    return CGPoint(
                        x: padLeft + plotW * xFrac,
                        y: padTop + plotH * (1.0 - yFrac)
                    )
                }

                if coords.count >= 2 {
                    var line = Path()
                    line.move(to: coords[0])
                    for pt in coords.dropFirst() {
                        line.addLine(to: pt)
                    }

                    var area = line
                    area.addLine(to: CGPoint(x: coords.last!.x, y: padTop + plotH))
                    area.addLine(to: CGPoint(x: coords.first!.x, y: padTop + plotH))
                    area.closeSubpath()

                    context.fill(area, with: .color(Color.accentColor.opacity(0.14)))
                    context.stroke(line, with: .color(Color.accentColor), lineWidth: 2.2)
                }

                for (idx, pt) in coords.enumerated() {
                    let dot = Path(ellipseIn: CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8))
                    context.fill(dot, with: .color(Color.accentColor))
                    context.stroke(dot, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 1.5)

                    if idx == 0 || idx == coords.count - 1 || coords.count <= 6 {
                        let dateStr = points[idx].scannedAt.formatted(.dateTime.month(.abbreviated).day())
                        let label = Text(dateStr).font(.caption2).foregroundStyle(.secondary)
                        context.draw(label, at: CGPoint(x: pt.x, y: size.height - 10), anchor: .center)
                    }
                }
            }

            if let first = points.first, let last = points.last {
                HStack {
                    Text("Earliest: \(ByteFormatting.format(first.totalAllocatedBytes, unitStyle: unitStyle))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Latest: \(ByteFormatting.format(last.totalAllocatedBytes, unitStyle: unitStyle))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
