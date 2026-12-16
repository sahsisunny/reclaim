import AppKit
import PlatformAbstraction
import ScannerCore
import SwiftUI

struct MainWindowView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        @Bindable var bindableState = appState

        VStack(spacing: 0) {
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
            }

            CollectorTrayBar()
        }
        .overlay(alignment: .top) {
            if let toast = appState.statusToastMessage {
                Text(toast)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.quaternary, lineWidth: 1))
                    .shadow(radius: 6, y: 3)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appState.statusToastMessage)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    chooseFolderAndScan()
                } label: {
                    Label(appState.l("Scan Folder"), systemImage: "folder.badge.plus")
                }
                .help("Choose a folder to scan (⌘O)")

                Menu {
                    Button(appState.l("Rescan")) {
                        appState.rescanCurrentRoot()
                    }
                    .disabled(appState.isScanning)

                    Button(appState.l("Refresh Changes") + (appState.pendingChangedPathsCount > 0 ? " (\(appState.pendingChangedPathsCount))" : "")) {
                        appState.incrementalRescan()
                    }
                    .disabled(appState.pendingChangedPathsCount == 0 || appState.isScanning || appState.isIncrementalRescanning)

                    Divider()

                    Button(appState.l("New Window")) {
                        openWindow(id: "main", value: WindowLaunchContext())
                    }
                } label: {
                    Label(appState.l("Rescan"), systemImage: "arrow.clockwise")
                } primaryAction: {
                    if !appState.isScanning {
                        appState.rescanCurrentRoot()
                    }
                }
                .disabled(appState.isScanning)
                .help("Rescan current root (⌘R) or refresh live filesystem changes")

                Button {
                    appState.saveCurrentSnapshot()
                } label: {
                    Label(appState.l("Save Snapshot"), systemImage: "camera")
                }
                .disabled(appState.scanTree == nil)
                .help("Save scan snapshot (⌘S)")

                Menu {
                    Button("Export Scan as CSV…") { appState.exportCurrentScanCSV() }
                    Button("Export Scan as JSON…") { appState.exportCurrentScanJSON() }
                    Divider()
                    Button("Export Redacted Diagnostics…") { appState.exportRedactedDiagnostics() }
                } label: {
                    Label(appState.l("Export"), systemImage: "square.and.arrow.up")
                }
                .disabled(appState.scanTree == nil)
                .help("Export scan results (⌘⇧S)")

                Button {
                    appState.showExclusionsSheet = true
                } label: {
                    Label(appState.l("Exclusions"), systemImage: "line.3.horizontal.decrease.circle")
                }
                .help("Manage scan exclusions")

                Button {
                    appState.showSafetySheet = true
                } label: {
                    Label(appState.l("Protected Areas"), systemImage: "lock.shield")
                }
                .help("What Reclaim never touches")

                Button {
                    appState.showInspector.toggle()
                } label: {
                    Label(appState.l("Inspector"), systemImage: "sidebar.right")
                }
                .help("Toggle Inspector (⌥⌘I)")
            }
        }
        .sheet(isPresented: $bindableState.showOnboarding) {
            OnboardingView()
                .environment(appState)
        }
        .sheet(isPresented: $bindableState.showReviewAndClean) {
            ReviewAndCleanSheet()
                .environment(appState)
        }
        .sheet(isPresented: $bindableState.showSafetySheet) {
            SafetyProtectedAreasView()
        }
        .sheet(isPresented: $bindableState.showUnreadableAreasSheet) {
            UnreadableAreasSheet()
                .environment(appState)
        }
        .sheet(isPresented: $bindableState.showExclusionsSheet) {
            ExclusionsSheet()
                .environment(appState)
        }
        .sheet(item: Binding(
            get: { appState.appUninstallTargetPath.map(AppUninstallTarget.init(path:)) },
            set: { appState.appUninstallTargetPath = $0?.path }
        )) { target in
            AppUninstallSheet(appPath: target.path)
                .environment(appState)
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
        case .volume:
            ExplorerWorkspaceView()
        case .smartCategory(let category):
            SmartCategoryDetailView(category: category)
        case .smartReview:
            SmartReviewView()
        case .systemData:
            SystemDataExplainerView()
        case .snapshots:
            SnapshotsHistoryView(initialFocusCompare: false)
        case .historyCompare:
            SnapshotsHistoryView(initialFocusCompare: true)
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

private struct AppUninstallTarget: Identifiable {
    var id: String { path }
    let path: String
}
