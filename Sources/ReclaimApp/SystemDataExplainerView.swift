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
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        summaryHeader(breakdown)
                        segmentedBar(breakdown)
                        bucketsSection(breakdown)
                        snapshotsSection
                    }
                    .padding(24)
                    .frame(maxWidth: 960)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                ProgressView("Analyzing System Data contributors…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func summaryHeader(_ breakdown: SystemDataBreakdown) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(appState.l("System Data Explained"))
                        .font(.title2.bold())
                    Text("Observed System Data contributors: \(appState.formatBytes(breakdown.totalObservedBytes))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if breakdown.purgeableBytes > 0 {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(appState.l("Purgeable Space"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(appState.formatBytes(breakdown.purgeableBytes))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.blue)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                }
            }

            Text(breakdown.explanationFooter)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func segmentedBar(_ breakdown: SystemDataBreakdown) -> some View {
        let nonZero = breakdown.buckets.filter { $0.allocatedBytes > 0 }
        let total = max(1, nonZero.reduce(UInt64(0)) { $0 &+ $1.allocatedBytes })

        return VStack(alignment: .leading, spacing: 10) {
            Text(appState.l("Breakdown by Contributor"))
                .font(.headline)

            if nonZero.isEmpty {
                Text("No large System Data contributors were observed in this scan root.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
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
                                .font(.caption)
                                .lineLimit(1)
                            Spacer()
                            Text(appState.formatBytes(bucket.allocatedBytes))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 1))
    }

    private func bucketsSection(_ breakdown: SystemDataBreakdown) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(appState.l("What You Can Do"))
                .font(.headline)

            ForEach(breakdown.buckets) { bucket in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(bucket.riskHint.badgeSymbol)
                        Text(bucket.title)
                            .font(.headline)
                        Spacer()
                        Text(bucket.id == "local-snapshots"
                             ? "\(breakdown.snapshotCount) snapshot\(breakdown.snapshotCount == 1 ? "" : "s")"
                             : appState.formatBytes(bucket.allocatedBytes))
                            .font(.callout.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Text(bucket.plainLanguageSummary)
                        .font(.callout)

                    HStack(alignment: .top, spacing: 6) {
                        Text("Tip:")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(bucket.whatYouCanDo)
                            .font(.caption)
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
                                            .font(.system(.caption2, design: .monospaced))
                                    }
                                    .buttonStyle(.reclaimSecondary)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                }
                .padding(14)
                .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 1))
            }
        }
    }

    private var snapshotsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(appState.l("Local APFS Time Machine Snapshots"))
                    .font(.headline)
                Spacer()
                Button("Refresh") {
                    Task { await appState.refreshVolumesAndPermissions() }
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }

            if let snapshotDeleteError {
                Text(snapshotDeleteError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            if appState.localSnapshots.isEmpty {
                Text("No local APFS Time Machine snapshots found on the startup volume.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
            } else {
                ForEach(appState.localSnapshots) { snap in
                    HStack {
                        Image(systemName: "camera.aperture")
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(snap.name)
                                .font(.system(.callout, design: .monospaced))
                            Text("Mount: \(snap.mountPath)\(snap.date.map { " • \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "")")
                                .font(.caption)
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
                    .padding(10)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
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
                    appState.recomputeInsights()
                    appState.showToast("Deleted snapshot \(snap.name)")
                case .failure(let error):
                    snapshotDeleteError = error.localizedDescription
                }
            }
        }
    }
}
