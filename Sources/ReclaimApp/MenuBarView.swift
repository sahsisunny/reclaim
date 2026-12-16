import AppKit
import PlatformAbstraction
import SwiftUI

struct MenuBarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let startup = appState.startupVolume {
                volumeSummary(startup)
            } else {
                Text("Reading volume information…")
                    .font(ReclaimTypography.body)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(spacing: 6) {
                Button {
                    openMainWindow(initialPath: appState.fileSystem.homeDirectoryPath)
                } label: {
                    Label("Quick Scan Home (~)", systemImage: "person.crop.circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.reclaimPrimary(fullWidth: true))

                Button {
                    let target = appState.startupVolume?.mountPath ?? "/"
                    openMainWindow(initialPath: target)
                } label: {
                    Label("Scan Startup Volume", systemImage: "internaldrive")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.reclaimSecondary(fullWidth: true))

                Button {
                    openMainWindow(initialPath: nil)
                } label: {
                    Label("Open Reclaim Window", systemImage: "macwindow")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.reclaimSecondary(fullWidth: true))
            }

            Divider()

            HStack(spacing: 4) {
                Button("Refresh") {
                    Task { await appState.refreshVolumesAndPermissions() }
                }
                .buttonStyle(.reclaimLink)

                Spacer()

                Button("About") {
                    openMainPage(.about)
                }
                .buttonStyle(.reclaimLink)

                Button("Settings") {
                    openMainPage(.settings)
                }
                .buttonStyle(.reclaimLink)

                Button("Quit Reclaim") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.reclaimLink(tint: .red))
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 280)
        .onAppear {
            Task { await appState.refreshVolumesAndPermissions() }
        }
    }

    private func volumeSummary(_ volume: VolumeInfo) -> some View {
        let total = max(1, Double(volume.totalBytes))
        let usedFrac = min(1.0, Double(volume.usedBytes) / total)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ReclaimAppIconView(size: 22)
                Text(volume.name)
                    .font(ReclaimTypography.sectionTitle)
                Spacer()
                Text(appState.formatBytes(volume.availableBytes) + " free")
                    .font(ReclaimTypography.bodyStrong.monospacedDigit())
                    .foregroundStyle(usedFrac > 0.88 ? .orange : .green)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(usedFrac > 0.88 ? Color.orange : Color.accentColor)
                        .frame(width: max(4, geo.size.width * usedFrac))
                }
            }
            .frame(height: 8)

            HStack {
                Text("Used: \(appState.formatBytes(volume.usedBytes))")
                Spacer()
                Text("Total: \(appState.formatBytes(volume.totalBytes))")
            }
            .font(ReclaimTypography.secondary)
            .foregroundStyle(.secondary)

            if volume.purgeableBytes > 0 {
                HStack {
                    Text("Purgeable (macOS managed)")
                    Spacer()
                    Text(appState.formatBytes(volume.purgeableBytes))
                        .foregroundStyle(.blue)
                }
                .font(ReclaimTypography.secondary)
                .foregroundStyle(.secondary)
            }

            let safe = appState.shared.menuBarSafeSavingsBytes
            if safe > 0 {
                HStack {
                    Text("Safe Smart Review Savings")
                    Spacer()
                    Text(appState.formatBytes(safe))
                        .foregroundStyle(.green)
                        .fontWeight(.semibold)
                }
                .font(ReclaimTypography.secondary)
            }
        }
    }

    private func openMainWindow(initialPath: String? = nil) {
        openWindow(id: "main", value: WindowLaunchContext(initialPath: initialPath))
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func openMainPage(_ selection: SidebarSelection) {
        if appState.shared.windowNavigationCallbacks.isEmpty {
            appState.shared.pendingNavigationSelection = selection
            openMainWindow(initialPath: nil)
        } else {
            appState.shared.navigateAnyWindow(to: selection)
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }
}
