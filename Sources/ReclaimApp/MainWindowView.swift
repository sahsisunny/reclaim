import AppKit
import PlatformAbstraction
import ScannerCore
import SwiftUI

struct MainWindowView: View {
    @Environment(AppState.self) private var appState
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 310)
        } detail: {
            HStack(spacing: 0) {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if appState.showInspector && shouldShowInspector {
                    Divider()
                    InspectorPanelView()
                }
            }
            .safeAreaInset(edge: .bottom) {
                CollectorTrayBar()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
                    .padding(.top, 4)
            }
        }
        .overlay(alignment: .top) {
            if let toast = appState.statusToastMessage {
                Text(toast)
                    .font(ReclaimTypography.bodyMedium)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .reclaimGlassCapsule(tint: .accentColor)
                    .shadow(radius: 8, y: 4)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appState.statusToastMessage)
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                if appState.sidebarSelection.isInPageUtility {
                    Button {
                        appState.navigateBackFromInPageSection()
                    } label: {
                        Label(appState.l("Back"), systemImage: "chevron.left")
                    }
                    .help("Return to previous view")
                }

                HStack(spacing: 7) {
                    Image(systemName: headerSystemImage)
                        .font(ReclaimTypography.sectionTitle)
                        .foregroundStyle(headerTint)
                    Text(headerTitle)
                        .font(ReclaimTypography.sectionTitle)
                        .lineLimit(1)
                    if let badge = headerContextBadge {
                        Text(badge)
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.quaternary.opacity(0.6), in: Capsule())
                    }
                }
                .padding(.horizontal, 4)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                if let progressLabel = appState.activeProgressLabel {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(progressLabel)
                            .font(ReclaimTypography.secondary.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)

                    if appState.isScanning {
                        Button {
                            appState.cancelScan()
                        } label: {
                            Label(appState.l("Stop"), systemImage: "stop.circle.fill")
                        }
                        .help("Stop active scan")
                    }
                } else if isScanWorkspace && appState.scanTree != nil {
                    if appState.pendingChangedPathsCount > 0 {
                        Button {
                            appState.incrementalRescan()
                        } label: {
                            Label(
                                "\(appState.l("Refresh Changes")) (\(appState.pendingChangedPathsCount))",
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                        }
                        .disabled(appState.isIncrementalRescanning)
                        .help("Refresh \(appState.pendingChangedPathsCount) filesystem changes (⇧⌘R)")
                    }

                    Button {
                        appState.rescanCurrentRoot()
                    } label: {
                        Label(appState.l("Rescan"), systemImage: "arrow.clockwise")
                    }
                    .help("Rescan current root (⌘R)")

                    Menu {
                        Button("Export Scan as CSV…") { appState.exportCurrentScanCSV() }
                        Button("Export Scan as JSON…") { appState.exportCurrentScanJSON() }
                    } label: {
                        Label(appState.l("Export"), systemImage: "square.and.arrow.up")
                    }
                    .help("Export scan results (⌘⇧S)")
                }

                if shouldShowInspector {
                    Button {
                        appState.showInspector.toggle()
                    } label: {
                        Label(appState.l("Inspector"), systemImage: "sidebar.right")
                    }
                    .help("Toggle Inspector (⌥⌘I)")
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    appState.openInPage(.about)
                } label: {
                    HStack(spacing: 6) {
                        ReclaimAppIconView(size: 16)
                        Text("Reclaim")
                            .font(ReclaimTypography.bodyStrong)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
                .help(appState.l("About Reclaim"))
            }
        }
        .onChange(of: appState.sidebarSelection) { _, selection in
            if case .volume(let mountPath) = selection {
                appState.selectedVolumePath = mountPath
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch appState.sidebarSelection {
        case .home:
            HomeVolumePickerView(volume: appState.selectedVolumeInfo)
        case .volume:
            ExplorerWorkspaceView()
        case .smartCategory(let category):
            SmartCategoryDetailView(category: category)
        case .smartReview:
            SmartReviewView()
        case .systemData:
            SystemDataExplainerView()
        case .reviewAndClean:
            ReviewAndCleanSheet()
        case .appUninstall(let path):
            AppUninstallSheet(appPath: path)
        case .settings:
            SettingsView()
        case .exclusions:
            ExclusionsSheet()
        case .safety:
            SafetyProtectedAreasView()
        case .permissions:
            OnboardingView()
        case .unreadableAreas:
            UnreadableAreasSheet()
        case .about:
            AboutView()
        }
    }

    private var isScanWorkspace: Bool {
        switch appState.sidebarSelection {
        case .volume, .smartCategory, .smartReview, .systemData:
            return true
        default:
            return false
        }
    }

    private var shouldShowInspector: Bool {
        switch appState.sidebarSelection {
        case .volume, .smartCategory:
            return appState.activeTree != nil
        default:
            return false
        }
    }

    private var headerTitle: String {
        switch appState.sidebarSelection {
        case .home:
            return appState.l("Home")
        case .volume(let mountPath):
            if let tree = appState.activeTree {
                let last = URL(fileURLWithPath: tree.rootPath).lastPathComponent
                return tree.rootPath == "/" ? "Macintosh HD" : (last.isEmpty ? tree.rootPath : last)
            }
            return appState.volumes.first(where: { $0.mountPath == mountPath })?.name ?? "Explorer"
        case .smartCategory(let category):
            return category.displayTitle
        case .smartReview:
            return appState.l("Smart Review")
        case .systemData:
            return appState.l("System Data")
        case .reviewAndClean:
            return appState.l("Review & Clean")
        case .appUninstall(let path):
            return "Uninstall \(URL(fileURLWithPath: path).lastPathComponent)"
        case .settings:
            return appState.l("Settings")
        case .exclusions:
            return appState.l("Scan Exclusions")
        case .safety:
            return appState.l("Protected Areas")
        case .permissions:
            return appState.l("Welcome to Reclaim")
        case .unreadableAreas:
            return "Unreadable Areas"
        case .about:
            return appState.l("About Reclaim")
        }
    }

    private var headerSystemImage: String {
        switch appState.sidebarSelection {
        case .home: "house.fill"
        case .volume: "internaldrive.fill"
        case .smartCategory(let category): category.systemImage
        case .smartReview: "sparkles"
        case .systemData: "gearshape.2.fill"
        case .reviewAndClean: "checkmark.shield.fill"
        case .appUninstall: "trash.fill"
        case .settings: "gearshape.fill"
        case .exclusions: "line.3.horizontal.decrease.circle.fill"
        case .safety: "lock.shield.fill"
        case .permissions: "checkmark.shield"
        case .unreadableAreas: "eye.slash.fill"
        case .about: "info.circle.fill"
        }
    }

    private var headerTint: Color {
        switch appState.sidebarSelection {
        case .home, .volume: .accentColor
        case .smartCategory: .blue
        case .smartReview, .reviewAndClean: .green
        case .systemData: .indigo
        case .appUninstall, .unreadableAreas: .orange
        case .settings, .exclusions: .accentColor
        case .safety: .green
        case .permissions, .about: .accentColor
        }
    }

    private var headerContextBadge: String? {
        switch appState.sidebarSelection {
        case .volume:
            if let tree = appState.activeTree {
                return appState.formatBytes(tree.totalAllocatedSize)
            }
            return nil
        case .smartReview:
            if let safe = appState.ruleEvaluation?.totalSafeReclaimableBytes, safe > 0 {
                return "\(appState.formatBytes(safe)) safe"
            }
            return nil
        default:
            return nil
        }
    }
}
