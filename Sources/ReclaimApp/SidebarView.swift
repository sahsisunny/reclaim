import PlatformAbstraction
import RulesEngine
import ScannerCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var bindableState = appState
        List(selection: $bindableState.sidebarSelection) {
            Section(appState.l("Start & Explore")) {
                HStack(spacing: 8) {
                    Label(appState.l("Home"), systemImage: "house.fill")
                    Spacer()
                    if let tree = appState.scanTree {
                        Text(appState.formatBytes(tree.totalAllocatedSize))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(appState.sidebarSelection == .home ? .white.opacity(0.9) : .secondary)
                    }
                }
                .tag(SidebarSelection.home)
            }

            Section(appState.l("Volumes")) {
                ForEach(appState.volumes) { volume in
                    let isSelected = appState.sidebarSelection == .volume(volume.mountPath)
                    let isScanningVolume = appState.isScanning && appState.selectedVolumePath == volume.mountPath
                    VolumeSidebarRow(
                        volume: volume,
                        isSelected: isSelected,
                        isScanning: isScanningVolume
                    )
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

            Section(appState.l("Insights")) {
                HStack {
                    Label(appState.l("Smart Review"), systemImage: "sparkles")
                    Spacer()
                    if appState.isPerformingCleanup || appState.shared.isUpdatingRulePack {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let safeBytes = appState.ruleEvaluation?.totalSafeReclaimableBytes, safeBytes > 0 {
                        let isSelected = appState.sidebarSelection == .smartReview
                        Text(appState.formatBytes(safeBytes))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? Color.white : Color.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                isSelected ? Color.white.opacity(0.22) : Color.green.opacity(0.14),
                                in: Capsule()
                            )
                    }
                }
                .tag(SidebarSelection.smartReview)

                HStack {
                    Label(appState.l("System Data"), systemImage: "gearshape.2")
                    Spacer()
                    if let sys = appState.systemDataBreakdown, sys.totalObservedBytes > 0 {
                        Text(appState.formatBytes(sys.totalObservedBytes))
                            .font(.caption)
                            .foregroundStyle(appState.sidebarSelection == .systemData ? .white.opacity(0.9) : .secondary)
                    }
                }
                .tag(SidebarSelection.systemData)
            }

            Section(appState.l("Smart Categories")) {
                ForEach(SmartCategoryKind.allCases) { kind in
                    SmartCategorySidebarRow(
                        kind: kind,
                        isSelected: appState.sidebarSelection == .smartCategory(kind)
                    )
                    .tag(SidebarSelection.smartCategory(kind))
                }
            }

            Section(appState.l("Settings & Safety")) {
                Label(appState.l("Settings"), systemImage: "gearshape.fill")
                    .tag(SidebarSelection.settings)

                HStack {
                    Label(appState.l("Scan Exclusions"), systemImage: "line.3.horizontal.decrease.circle")
                    Spacer()
                    if !appState.exclusions.isEmpty {
                        Text("\(appState.exclusions.count)")
                            .font(.caption)
                            .foregroundStyle(appState.sidebarSelection == .exclusions ? .white.opacity(0.9) : .secondary)
                    }
                }
                .tag(SidebarSelection.exclusions)

                Label(appState.l("Protected Areas"), systemImage: "lock.shield")
                    .tag(SidebarSelection.safety)

                Label(appState.l("About Reclaim"), systemImage: "info.circle")
                    .tag(SidebarSelection.about)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if let progressLabel = appState.activeProgressLabel {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(progressLabel)
                        .font(ReclaimTypography.secondary.weight(.medium).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    if appState.isScanning {
                        Button {
                            appState.cancelScan()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Cancel Scan")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .reclaimGlassSurface(cornerRadius: 12, tint: .accentColor)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
        }
    }
}

private struct VolumeSidebarRow: View {
    @Environment(AppState.self) private var appState
    let volume: VolumeInfo
    let isSelected: Bool
    let isScanning: Bool

    private var usedFraction: Double {
        guard volume.totalBytes > 0 else { return 0 }
        return min(1.0, Double(volume.usedBytes) / Double(volume.totalBytes))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: volume.isStartupVolume ? "internaldrive.fill" : "externaldrive.fill")
                    .font(.body)
                    .foregroundStyle(isSelected ? Color.white : (volume.isStartupVolume ? Color.accentColor : Color.secondary))
                Text(volume.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .lineLimit(1)
                if volume.isStartupVolume {
                    Text("Startup")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isSelected ? Color.white : .secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            isSelected ? AnyShapeStyle(Color.white.opacity(0.22)) : AnyShapeStyle(.quaternary.opacity(0.6)),
                            in: Capsule()
                        )
                }
                Spacer()
                if isScanning {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(isSelected ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(.quaternary))
                    Capsule()
                        .fill(isSelected ? Color.white : (usedFraction > 0.88 ? Color.orange : Color.accentColor))
                        .frame(width: max(2, geo.size.width * usedFraction))
                }
            }
            .frame(height: 5)

            HStack {
                Text("\(appState.formatBytes(volume.availableBytes)) free")
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.white.opacity(0.92) : .secondary)
                Spacer()
                if volume.purgeableBytes > 0 {
                    Text("\(appState.formatBytes(volume.purgeableBytes)) purgeable")
                        .font(.caption)
                        .foregroundStyle(isSelected ? Color.white : .blue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            isSelected ? Color.white.opacity(0.20) : Color.blue.opacity(0.1),
                            in: Capsule()
                        )
                }
            }
        }
        .padding(.vertical, 3)
    }
}

private struct SmartCategorySidebarRow: View {
    @Environment(AppState.self) private var appState
    let kind: SmartCategoryKind
    let isSelected: Bool

    private var summary: SmartCategorySummary? {
        appState.smartCategories.first(where: { $0.category == kind })
    }

    private var isBusyCategory: Bool {
        kind == .duplicates && (appState.isFindingDuplicates || appState.isFindingSimilarPhotos)
    }

    var body: some View {
        HStack {
            Label(kind == .duplicates ? appState.l("Duplicates") : kind.displayTitle, systemImage: kind.systemImage)
            Spacer()
            if isBusyCategory {
                ProgressView()
                    .controlSize(.mini)
            } else if let summary, summary.totalBytes > 0 {
                Text(appState.formatBytes(summary.totalBytes))
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : .secondary)
            } else if let summary, summary.itemCount > 0 {
                Text("\(summary.itemCount)")
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : .secondary)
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
