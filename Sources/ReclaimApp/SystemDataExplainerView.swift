import PlatformAbstraction
import RulesEngine
import ScannerCore
import SwiftUI

struct SystemDataExplainerView: View {
    @Environment(AppState.self) private var appState
    @Environment(SharedReclaimServices.self) private var shared

    @State private var snapshotToDelete: LocalSnapshotInfo?
    @State private var isDeletingSnapshot: Bool = false
    @State private var snapshotDeleteError: String?

    private var breakdown: SystemDataBreakdown? {
        appState.systemDataBreakdown
    }

    var body: some View {
        VStack(spacing: 0) {
            if appState.scanTree == nil {
                ContentUnavailableView(
                    "Scan a Volume to Explain System Data",
                    systemImage: "gearshape.2",
                    description: Text("Reclaim translates macOS “System Data” into plain-language categories like Caches, Xcode DerivedData, Docker images, Purgeable space, and APFS Snapshots.")
                )
            } else if let breakdown {
                ReclaimPageScrollView {
                    summaryHeader(breakdown)
                    segmentedBar(breakdown)
                    bucketsSection(breakdown)
                    snapshotsSection
                }
            } else {
                ProgressView("Analyzing System Data contributors…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func summaryHeader(_ breakdown: SystemDataBreakdown) -> some View {
        ReclaimBanner(
            icon: "gearshape.2.fill",
            tint: .indigo,
            title: "Observed System Data: \(appState.formatBytes(breakdown.totalObservedBytes))",
            message: breakdown.explanationFooter
        ) {
            if breakdown.purgeableBytes > 0 {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(appState.l("Purgeable Space"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(appState.formatBytes(breakdown.purgeableBytes))
                        .font(ReclaimTypography.bodyStrong.monospacedDigit())
                        .foregroundStyle(.blue)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private func segmentedBar(_ breakdown: SystemDataBreakdown) -> some View {
        let nonZero = breakdown.buckets.filter { $0.allocatedBytes > 0 }
        let total = max(1, nonZero.reduce(UInt64(0)) { $0 &+ $1.allocatedBytes })

        return ReclaimSectionCard(
            icon: "chart.bar.xaxis",
            tint: .blue,
            title: appState.l("Breakdown by Contributor"),
            subtitle: "Non-overlapping observed categories inside your startup scan."
        ) {
            if nonZero.isEmpty {
                Text("No large System Data contributors were observed in this scan root.")
                    .font(ReclaimTypography.body)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            ForEach(Array(nonZero.enumerated()), id: \.element.id) { idx, bucket in
                                let fraction = Double(bucket.allocatedBytes) / Double(total)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(ReclaimPalette.color(forFolderIndex: idx, mode: appState.colorPalette))
                                    .frame(width: max(4, geo.size.width * fraction))
                                    .help("\(bucket.title): \(appState.formatBytes(bucket.allocatedBytes))")
                            }
                        }
                    }
                    .frame(height: 18)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 8)], alignment: .leading, spacing: 6) {
                        ForEach(Array(nonZero.enumerated()), id: \.element.id) { idx, bucket in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(ReclaimPalette.color(forFolderIndex: idx, mode: appState.colorPalette))
                                    .frame(width: 8, height: 8)
                                Text(bucket.title)
                                    .font(ReclaimTypography.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Text(appState.formatBytes(bucket.allocatedBytes))
                                    .font(ReclaimTypography.secondary.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func bucketsSection(_ breakdown: SystemDataBreakdown) -> some View {
        ReclaimSectionCard(
            icon: "checklist",
            tint: .green,
            title: appState.l("What You Can Do"),
            subtitle: "Actionable guidance and folder shortcuts for each System Data bucket."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(breakdown.buckets) { bucket in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(bucket.riskHint.badgeSymbol)
                            Text(bucket.title)
                                .font(ReclaimTypography.sectionTitle)
                            Spacer()
                            Text(bucket.id == "local-snapshots"
                                 ? "\(breakdown.snapshotCount) snapshot\(breakdown.snapshotCount == 1 ? "" : "s")"
                                 : appState.formatBytes(bucket.allocatedBytes))
                                .font(ReclaimTypography.bodyStrong.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Text(bucket.plainLanguageSummary)
                            .font(ReclaimTypography.body)

                        HStack(alignment: .top, spacing: 6) {
                            Text("Tip:")
                                .font(ReclaimTypography.secondary.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(bucket.whatYouCanDo)
                                .font(ReclaimTypography.secondary)
                                .foregroundStyle(.secondary)
                        }

                        if !bucket.relatedPaths.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(bucket.relatedPaths, id: \.self) { path in
                                        Button {
                                            if let nodeID = appState.scanTree?.findNode(byPath: path) {
                                                appState.jumpToNodeInExplorer(nodeID)
                                            } else {
                                                appState.permissionsProvider.revealInFileBrowser(path: path)
                                            }
                                        } label: {
                                            Label(path, systemImage: "folder")
                                                .font(ReclaimTypography.secondaryMono)
                                        }
                                        .buttonStyle(.reclaimSecondary)
                                        .controlSize(.small)
                                    }
                                }
                            }
                        }
                    }
                    .reclaimRowSurface()
                }
            }
        }
    }

    private var snapshotsSection: some View {
        ReclaimSectionCard(
            icon: "camera.aperture",
            tint: .blue,
            title: appState.l("Local APFS Time Machine Snapshots"),
            subtitle: "Local volume snapshots managed automatically or thinned via Admin Helper."
        ) {
            Button("Refresh") {
                Task { await appState.refreshVolumesAndPermissions() }
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if let snapshotDeleteError {
                    Text(snapshotDeleteError)
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.red)
                        .reclaimRowSurface()
                }

                if appState.localSnapshots.isEmpty {
                    Text("No local APFS Time Machine snapshots found on the startup volume.")
                        .font(ReclaimTypography.body)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .reclaimRowSurface()
                } else {
                    ForEach(appState.localSnapshots) { snap in
                        HStack {
                            Image(systemName: "camera.aperture")
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(snap.name)
                                    .font(ReclaimTypography.bodyMono)
                                Text("Mount: \(snap.mountPath)\(snap.date.map { " • \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "")")
                                    .font(ReclaimTypography.secondary)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Delete Snapshot", role: .destructive) {
                                snapshotToDelete = snap
                            }
                            .buttonStyle(.reclaimDestructive)
                            .controlSize(.small)
                            .disabled(isDeletingSnapshot)
                        }
                        .reclaimRowSurface()
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete Local APFS Snapshot?",
            isPresented: Binding(
                get: { snapshotToDelete != nil },
                set: { if !$0 { snapshotToDelete = nil } }
            ),
            presenting: snapshotToDelete
        ) { snap in
            Button("Delete Snapshot", role: .destructive) {
                confirmDeleteSnapshot(snap)
            }
            Button("Cancel", role: .cancel) {
                snapshotToDelete = nil
            }
        } message: { snap in
            Text("Reclaim will ask the optional Privileged Admin Helper to delete local snapshot “\(snap.name)” on \(snap.mountPath). This cannot be undone.")
        }
    }

    private func confirmDeleteSnapshot(_ snap: LocalSnapshotInfo) {
        snapshotDeleteError = nil
        isDeletingSnapshot = true
        Task {
            let result = await shared.deleteLocalSnapshot(snap)
            await MainActor.run {
                isDeletingSnapshot = false
                snapshotToDelete = nil
                switch result {
                case .success:
                    appState.showToast("Deleted snapshot \(snap.name)")
                    Task { await shared.notifyWorkspaceMutated(changedPaths: []) }
                case .failure(let error):
                    snapshotDeleteError = error.localizedDescription
                }
            }
        }
    }
}
