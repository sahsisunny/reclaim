import AppKit
import PlatformAbstraction
import ScannerCore
import Snapshots
import SwiftUI

struct HomeVolumePickerView: View {
    @Environment(AppState.self) private var appState
    let volume: VolumeInfo?

    private var targetPath: String {
        volume?.mountPath ?? "/"
    }

    private var targetName: String {
        volume?.name ?? "Macintosh HD"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if appState.fdaStatus != .granted {
                    fdaNoticeBanner
                }

                if let volume {
                    volumeHeroCard(volume)
                } else {
                    fallbackHeroCard
                }

                quickWinsSection

                if !appState.savedScans.isEmpty {
                    recentSnapshotsSection
                }
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var fdaNoticeBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Running in Limited Mode (Full Disk Access Not Granted)")
                    .font(.headline)
                Text("Reclaim can scan your Home folder and apps, while protected folders like Mail, Safari, and system caches will appear as transparent gaps.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Grant Full Disk Access") {
                appState.permissionsProvider.openFullDiskAccessSettings()
            }
            .buttonStyle(.reclaimPrimary)
            Button("Check Again") {
                Task { await appState.refreshVolumesAndPermissions() }
            }
            .buttonStyle(.reclaimSecondary)
        }
        .padding(16)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.orange.opacity(0.3), lineWidth: 1)
        )
    }

    private func volumeHeroCard(_ volume: VolumeInfo) -> some View {
        let total = max(1, Double(volume.totalBytes))
        let purgeable = min(Double(volume.purgeableBytes), total)
        let usedExcludingPurgeable = max(0, Double(volume.usedBytes) - purgeable)
        let free = max(0, Double(volume.availableBytes))

        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(systemName: volume.isStartupVolume ? "internaldrive.fill" : "externaldrive.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 56, height: 56)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(volume.name)
                            .font(.title2.bold())
                        Text(volume.fileSystemType)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                        if volume.isStartupVolume {
                            Text("Startup Volume")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.blue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.blue.opacity(0.12), in: Capsule())
                        }
                    }
                    Text("Mount path: \(volume.mountPath)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            // Segmented Capacity Bar
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.accentColor)
                            .frame(width: max(0, geo.size.width * (usedExcludingPurgeable / total)))
                        if purgeable > 0 {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.blue.opacity(0.45))
                                .frame(width: max(0, geo.size.width * (purgeable / total)))
                        }
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.secondary.opacity(0.18))
                            .frame(width: max(0, geo.size.width * (free / total)))
                    }
                }
                .frame(height: 14)

                HStack(spacing: 18) {
                    legendDot(color: Color.accentColor, label: "Used", value: appState.formatBytes(volume.usedBytes))
                    if volume.purgeableBytes > 0 {
                        legendDot(color: Color.blue.opacity(0.55), label: "Purgeable", value: appState.formatBytes(volume.purgeableBytes))
                    }
                    legendDot(color: Color.secondary.opacity(0.35), label: "Available", value: appState.formatBytes(volume.availableBytes))
                    Spacer()
                    Text("Capacity: \(appState.formatBytes(volume.totalBytes))")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack(spacing: 12) {
                Button {
                    appState.startScan(path: volume.mountPath)
                } label: {
                    Label("Scan \(volume.name)", systemImage: "magnifyingglass")
                }
                .buttonStyle(.reclaimPrimary)
                .controlSize(.large)

                if volume.isStartupVolume {
                    Button {
                        appState.startScan(path: appState.fileSystem.homeDirectoryPath)
                    } label: {
                        Label("Scan Home Folder (~)", systemImage: "house")
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.large)
                }

                Button {
                    chooseFolderAndScan()
                } label: {
                    Label("Choose Folder…", systemImage: "folder")
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.large)

                Spacer()
            }
        }
        .padding(22)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }

    private var fallbackHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Select a Folder or Volume to Scan")
                .font(.title2.bold())
            Text("Reclaim analyzes your APFS disk usage locally without modifying anything until you confirm.")
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button("Scan \(targetName)") {
                    appState.startScan(path: targetPath)
                }
                .buttonStyle(.reclaimPrimary)
                .controlSize(.large)
                Button("Choose Folder…") {
                    chooseFolderAndScan()
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.large)
            }
        }
        .padding(22)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary, lineWidth: 1))
    }

    private var quickWinsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What Reclaim Helps You Uncover")
                .font(.headline)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                quickWinCard(
                    icon: "circle.dashed",
                    color: .blue,
                    title: "Interactive Disk Maps",
                    detail: "Drill into folders with Sunburst, Squarified Treemap, and virtualized List views."
                )
                quickWinCard(
                    icon: "sparkles",
                    color: .green,
                    title: "Safe Smart Review",
                    detail: "Find Xcode DerivedData, old logs, Homebrew caches, and inactive node_modules with plain-English explanations."
                )
                quickWinCard(
                    icon: "doc.on.doc",
                    color: .purple,
                    title: "Exact Duplicates & Undo",
                    detail: "Verify byte-identical duplicates with SHA-256 and move items to Trash with one-click Undo."
                )
            }
        }
    }

    private var recentSnapshotsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent Saved Scans")
                    .font(.headline)
                Spacer()
                Button("View All") {
                    appState.sidebarSelection = .snapshots
                }
                .buttonStyle(.reclaimLink)
                .controlSize(.small)
            }

            ForEach(appState.savedScans.prefix(3)) { snap in
                HStack {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snap.title)
                            .font(.subheadline.weight(.medium))
                        Text("\(snap.rootPath) • \(snap.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(appState.formatBytes(snap.totalAllocatedBytes))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Button("Open") {
                        appState.loadSnapshot(id: snap.id)
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }
                .padding(12)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func quickWinCard(icon: String, color: Color, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
    }

    private func legendDot(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
            Text("\(label): \(value)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func chooseFolderAndScan() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"
        if panel.runModal() == .OK, let url = panel.url {
            appState.startScan(path: url.path)
        }
    }
}
