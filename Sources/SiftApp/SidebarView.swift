import PlatformAbstraction
import RulesEngine
import ScannerCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var bindableState = appState
        List(selection: $bindableState.sidebarSelection) {
            Section(appState.l("Volumes")) {
                ForEach(appState.volumes) { volume in
                    VolumeSidebarRow(volume: volume)
                        .tag(SidebarSelection.volume(volume.mountPath))
                        .contextMenu {
                            Button(appState.l("Open in New Window")) {
                                openWindow(id: "main", value: appState.shared.makeNewWindowContext(initialPath: volume.mountPath, autoScan: true))
                            }
                            Button("Scan \(volume.name)") {
                                appState.startScan(path: volume.mountPath)
                            }
                        }
                }
            }

            Section(appState.l("Insights & History")) {
                HStack {
                    Label(appState.l("Smart Review"), systemImage: "sparkles")
                    Spacer()
                    if let safeBytes = appState.ruleEvaluation?.totalSafeReclaimableBytes, safeBytes > 0 {
                        Text(appState.formatBytes(safeBytes))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.green.opacity(0.14), in: Capsule())
                    }
                }
                .tag(SidebarSelection.smartReview)

                HStack {
                    Label(appState.l("System Data"), systemImage: "gearshape.2")
                    Spacer()
                    if let sys = appState.systemDataBreakdown, sys.totalObservedBytes > 0 {
                        Text(appState.formatBytes(sys.totalObservedBytes))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarSelection.systemData)

                HStack {
                    Label(appState.l("Saved Scans & Timeline"), systemImage: "clock.arrow.circlepath")
                    Spacer()
                    if !appState.savedScans.isEmpty {
                        Text("\(appState.savedScans.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarSelection.snapshots)

                Label(appState.l("Compare Scans"), systemImage: "arrow.left.arrow.right")
                    .tag(SidebarSelection.historyCompare)
            }

            Section(appState.l("Smart Categories")) {
                ForEach(SmartCategoryKind.allCases) { kind in
                    SmartCategorySidebarRow(kind: kind)
                        .tag(SidebarSelection.smartCategory(kind))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Divider()
                HStack(spacing: 8) {
                    Button {
                        appState.showSafetySheet = true
                    } label: {
                        Label(appState.l("Protected Areas"), systemImage: "lock.shield")
                    }
                    .buttonStyle(.reclaimGhost)
                    .controlSize(.small)

                    Spacer()

                    Button {
                        appState.showOnboarding = true
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(appState.fdaStatus == .granted ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(appState.fdaStatus == .granted ? "FDA" : "Limited")
                        }
                    }
                    .buttonStyle(.reclaimGhost)
                    .controlSize(.small)
                    .help(appState.fdaStatus == .granted ? "Full Disk Access granted" : "Limited Mode — click to check Full Disk Access")

                    Menu {
                        Button {
                            openWindow(id: "about")
                        } label: {
                            Label("About Reclaim", systemImage: "info.circle")
                        }
                        Button {
                            openWindow(id: "privacy")
                        } label: {
                            Label("Privacy Policy", systemImage: "hand.raised")
                        }
                        Button {
                            openWindow(id: "terms")
                        } label: {
                            Label("Terms of Use", systemImage: "doc.text")
                        }
                        Divider()
                        Button {
                            appState.showOnboarding = true
                        } label: {
                            Label("Welcome & Permissions…", systemImage: "checkmark.shield")
                        }
                        Button {
                            openSettings()
                        } label: {
                            Label("Settings…", systemImage: "gear")
                        }
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("About Reclaim, Privacy Policy, Terms of Use & Settings")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(.bar)
        }
    }
}

private struct VolumeSidebarRow: View {
    @Environment(AppState.self) private var appState
    let volume: VolumeInfo

    private var usedFraction: Double {
        guard volume.totalBytes > 0 else { return 0 }
        return min(1.0, Double(volume.usedBytes) / Double(volume.totalBytes))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: volume.isStartupVolume ? "internaldrive.fill" : "externaldrive.fill")
                    .foregroundStyle(volume.isStartupVolume ? Color.accentColor : Color.secondary)
                Text(volume.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                if volume.isStartupVolume {
                    Text("Startup")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.quaternary.opacity(0.6), in: Capsule())
                }
                Spacer()
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                    Capsule()
                        .fill(usedFraction > 0.88 ? Color.orange : Color.accentColor)
                        .frame(width: max(2, geo.size.width * usedFraction))
                }
            }
            .frame(height: 5)

            HStack {
                Text("\(appState.formatBytes(volume.availableBytes)) free")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                if volume.purgeableBytes > 0 {
                    Text("\(appState.formatBytes(volume.purgeableBytes)) purgeable")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.blue.opacity(0.1), in: Capsule())
                }
            }
        }
        .padding(.vertical, 3)
    }
}

private struct SmartCategorySidebarRow: View {
    @Environment(AppState.self) private var appState
    let kind: SmartCategoryKind

    private var summary: SmartCategorySummary? {
        appState.smartCategories.first(where: { $0.category == kind })
    }

    var body: some View {
        HStack {
            Label(kind == .duplicates ? appState.l("Duplicates") : kind.displayTitle, systemImage: kind.systemImage)
            Spacer()
            if let summary, summary.totalBytes > 0 {
                Text(appState.formatBytes(summary.totalBytes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let summary, summary.itemCount > 0 {
                Text("\(summary.itemCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension SmartCategoryKind {
    var systemImage: String {
        switch self {
        case .largeFiles: "doc.badge.ellipsis"
        case .oldAndUnused: "clock.badge.exclamationmark"
        case .downloads: "arrow.down.circle"
        case .duplicates: "doc.on.doc"
        case .cachesAndLogs: "tray.full"
        case .developerData: "hammer"
        case .appLeftovers: "app.badge.checkmark"
        case .mailAndMessages: "envelope"
        case .iosBackups: "iphone"
        case .trash: "trash"
        }
    }
}
