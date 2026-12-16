import AppKit
import PlatformAbstraction
import ScannerCore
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
        ReclaimPageScrollView {
            if appState.fdaStatus != .granted {
                fdaNoticeBanner
            }

            if let activeTree = appState.scanTree {
                activeScanResumeBanner(activeTree)
            }

            if let volume {
                volumeHeroCard(volume)
            } else {
                fallbackHeroCard
            }

            quickScanTargetsSection

            quickWinsSection
        }
    }

    private func activeScanResumeBanner(_ tree: ScanTree) -> some View {
        let name = URL(fileURLWithPath: tree.rootPath).lastPathComponent
        let titleRoot = name.isEmpty ? tree.rootPath : name
        return ReclaimBanner(
            icon: appState.isScanning ? "arrow.triangle.2.circlepath.circle.fill" : "chart.pie.fill",
            tint: .accentColor,
            title: "Current Scan Ready: \(titleRoot)",
            message: "\(tree.rootPath) • \(appState.formatBytes(tree.totalAllocatedSize)) • \(tree.nodeCount.formatted()) items"
        ) {
            Button {
                appState.sidebarSelection = .volume(appState.selectedVolumePath)
            } label: {
                Label("Open Explorer", systemImage: "arrow.right.circle.fill")
            }
            .buttonStyle(.reclaimPrimary)
            .controlSize(.regular)
        }
    }

    private var quickScanTargetsSection: some View {
        let home = appState.fileSystem.homeDirectoryPath
        let libraryPath = (home as NSString).appendingPathComponent("Library")
        let downloadsPath = (home as NSString).appendingPathComponent("Downloads")
        let developerPath = (libraryPath as NSString).appendingPathComponent("Developer")

        return VStack(alignment: .leading, spacing: 12) {
            Text("Choose What to Scan")
                .font(.headline)

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                spacing: 12
            ) {
                scanTargetButton(
                    icon: "internaldrive.fill",
                    color: .blue,
                    title: "Full Drive",
                    subtitle: targetPath,
                    action: { appState.startScan(path: targetPath) }
                )
                scanTargetButton(
                    icon: "person.crop.circle.fill",
                    color: .indigo,
                    title: "Home Folder",
                    subtitle: "~ (User files, caches & Trash)",
                    action: { appState.startScan(path: home) }
                )
                scanTargetButton(
                    icon: "books.vertical.fill",
                    color: .orange,
                    title: "User Library",
                    subtitle: "~/Library (Caches, Logs, Containers)",
                    action: { appState.startScan(path: libraryPath) }
                )
                scanTargetButton(
                    icon: "arrow.down.circle.fill",
                    color: .teal,
                    title: "Downloads",
                    subtitle: "~/Downloads (DMGs & archives)",
                    action: { appState.startScan(path: downloadsPath) }
                )
                scanTargetButton(
                    icon: "hammer.fill",
                    color: .purple,
                    title: "Developer Data",
                    subtitle: "~/Library/Developer (Xcode & Simulators)",
                    action: { appState.startScan(path: developerPath) }
                )
                scanTargetButton(
                    icon: "folder.badge.plus",
                    color: .green,
                    title: "Choose Folder…",
                    subtitle: "Pick any folder or external drive",
                    action: chooseFolderAndScan
                )
            }
        }
    }

    private func scanTargetButton(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 34, height: 34)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(ReclaimTypography.bodyMedium)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .buttonStyle(.reclaimTile(tint: color))
        .disabled(appState.isScanning)
    }

    private var fdaNoticeBanner: some View {
        ReclaimBanner(
            icon: "exclamationmark.shield.fill",
            tint: .orange,
            title: "Running in Limited Mode (Full Disk Access Not Granted)",
            message: "Reclaim can scan your Home folder and apps, while protected folders like Mail, Safari, and system caches will appear as transparent gaps."
        ) {
            HStack(spacing: 8) {
                Button("Grant Full Disk Access") {
                    appState.permissionsProvider.openFullDiskAccessSettings()
                }
                .buttonStyle(.reclaimPrimary)
                .controlSize(.small)
                Button("Check Again") {
                    Task { await appState.refreshVolumesAndPermissions() }
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }
        }
    }

    private func volumeHeroCard(_ volume: VolumeInfo) -> some View {
        let total = max(1, Double(volume.totalBytes))
        let purgeable = min(Double(volume.purgeableBytes), total)
        let usedExcludingPurgeable = max(0, Double(volume.usedBytes) - purgeable)
        let free = max(0, Double(volume.availableBytes))

        return ReclaimCard(padding: 20) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    Image(systemName: volume.isStartupVolume ? "internaldrive.fill" : "externaldrive.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 54, height: 54)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(volume.name)
                                .font(ReclaimTypography.pageTitle)
                            ReclaimStatusPill(text: volume.fileSystemType, tint: .secondary)
                            if volume.isStartupVolume {
                                ReclaimStatusPill(text: "Startup Volume", tint: .blue)
                            }
                        }
                        Text("Mount path: \(volume.mountPath)")
                            .font(ReclaimTypography.secondary)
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
                            .font(ReclaimTypography.secondary.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Divider().opacity(0.45)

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
                            Label("Scan Home Folder (~)", systemImage: "person.crop.circle")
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
        }
    }

    private var fallbackHeroCard: some View {
        ReclaimCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Select a Folder or Volume to Scan")
                    .font(ReclaimTypography.pageTitle)
                Text("Reclaim analyzes your APFS disk usage locally without modifying anything until you confirm.")
                    .font(ReclaimTypography.body)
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
        }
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

    private func quickWinCard(icon: String, color: Color, title: String, detail: String) -> some View {
        ReclaimCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title)
                    .font(ReclaimTypography.sectionTitle)
                Text(detail)
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func legendDot(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
            Text("\(label): \(value)")
                .font(ReclaimTypography.secondary)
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
