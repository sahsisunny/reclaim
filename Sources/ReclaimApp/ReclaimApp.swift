import AppKit
import PlatformAbstraction
import ScannerCore
import SwiftUI

private struct FocusedAppStateKey: FocusedValueKey {
    typealias Value = AppState
}

extension FocusedValues {
    var activeAppState: AppState? {
        get { self[FocusedAppStateKey.self] }
        set { self[FocusedAppStateKey.self] = newValue }
    }
}

@MainActor
final class ReclaimAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.applicationIconImage = ReclaimBrandIcon.appIconImage(size: 512)
        NSWindow.allowsAutomaticWindowTabbing = true
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

private struct WindowScopedRootView: View {
    let shared: SharedReclaimServices
    let launchContext: WindowLaunchContext
    @State private var appState: AppState?

    var body: some View {
        Group {
            if let appState {
                MainWindowView()
                    .environment(appState)
                    .environment(shared)
                    .focusedSceneValue(\.activeAppState, appState)
                    .frame(minWidth: 1080, minHeight: 680)
                    .preferredColorScheme(appState.appearanceMode.colorScheme)
                    .onAppear { [weak appState] in
                        shared.onOpenSmartReviewFromNotification = { [weak appState] in
                            appState?.sidebarSelection = .smartReview
                            NSApplication.shared.activate(ignoringOtherApps: true)
                        }
                    }
                    .onDisappear {
                        shared.windowInsightsCallbacks.removeValue(forKey: appState.windowID)
                    }
            } else {
                Color.clear
                    .frame(minWidth: 1080, minHeight: 680)
            }
        }
        .onAppear {
            if appState == nil {
                appState = AppState(shared: shared, launchContext: launchContext)
            }
        }
    }
}

@main
struct ReclaimApp: App {
    @NSApplicationDelegateAdaptor(ReclaimAppDelegate.self) private var appDelegate
    @State private var sharedServices: SharedReclaimServices
    @State private var rootAppState: AppState
    @FocusedValue(\.activeAppState) private var focusedAppState
    @Environment(\.openWindow) private var openWindow

    init() {
        let shared = SharedReclaimServices()
        self._sharedServices = State(initialValue: shared)
        self._rootAppState = State(initialValue: AppState(shared: shared, isAuxiliaryRoot: true))
    }

    private var activeAppState: AppState {
        focusedAppState ?? rootAppState
    }

    var body: some Scene {
        WindowGroup("Reclaim", id: "main", for: WindowLaunchContext.self) { $context in
            WindowScopedRootView(shared: sharedServices, launchContext: context)
        } defaultValue: {
            WindowLaunchContext()
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(rootAppState.l("About Reclaim")) {
                    openWindow(id: "about")
                }
            }

            CommandGroup(replacing: .newItem) {
                Button(rootAppState.l("New Window")) {
                    openWindow(id: "main", value: WindowLaunchContext())
                }
                .keyboardShortcut("n", modifiers: [.command])

                Divider()

                Button(activeAppState.l("Scan Folder") + "…") {
                    chooseFolderAndScan()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Button(activeAppState.l("Rescan")) {
                    activeAppState.rescanCurrentRoot()
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(activeAppState.isScanning)

                Button(activeAppState.l("Refresh Changes")) {
                    activeAppState.incrementalRescan()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(activeAppState.pendingChangedPathsCount == 0 || activeAppState.isScanning || activeAppState.isIncrementalRescanning)
            }

            CommandGroup(after: .saveItem) {
                Button(activeAppState.l("Save Snapshot")) {
                    activeAppState.saveCurrentSnapshot()
                }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(activeAppState.scanTree == nil)

                Button("Export Scan as CSV…") {
                    activeAppState.exportCurrentScanCSV()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(activeAppState.scanTree == nil)

                Button("Export Scan as JSON…") {
                    activeAppState.exportCurrentScanJSON()
                }
                .disabled(activeAppState.scanTree == nil)
            }

            CommandGroup(after: .textEditing) {
                Button("Find in Scan") {
                    activeAppState.requestSearchFocus()
                }
                .keyboardShortcut("f", modifiers: [.command])
            }

            CommandMenu("Navigate") {
                Button("Back") {
                    activeAppState.navigateBack()
                }
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(!activeAppState.canNavigateBack)

                Button("Forward") {
                    activeAppState.navigateForward()
                }
                .keyboardShortcut("]", modifiers: [.command])
                .disabled(!activeAppState.canNavigateForward)

                Button("Enclosing Folder") {
                    activeAppState.navigateUp()
                }
                .keyboardShortcut(.upArrow, modifiers: [.command])
                .disabled(!activeAppState.canNavigateUp)

                Divider()

                Picker("View Mode", selection: Binding(
                    get: { activeAppState.viewMode },
                    set: { activeAppState.viewMode = $0 }
                )) {
                    ForEach(ViewMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.inline)

                Button("Sunburst View") {
                    activeAppState.viewMode = .sunburst
                }
                .keyboardShortcut("1", modifiers: [.command])

                Button("Treemap View") {
                    activeAppState.viewMode = .treemap
                }
                .keyboardShortcut("2", modifiers: [.command])

                Button("List View") {
                    activeAppState.viewMode = .list
                }
                .keyboardShortcut("3", modifiers: [.command])

                Divider()

                Button("Toggle Inspector") {
                    activeAppState.showInspector.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .option])

                Button("Quick Look Selected") {
                    activeAppState.toggleQuickLookForSelection()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(activeAppState.selectedPath == nil)

                Button(activeAppState.l("Add Selected to Collector")) {
                    if activeAppState.selectedNodeID != invalidNodeID {
                        activeAppState.addToCollector(nodeID: activeAppState.selectedNodeID)
                    }
                }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(activeAppState.selectedNodeID == invalidNodeID)
            }

            CommandGroup(replacing: .help) {
                Button("What Reclaim Never Touches…") {
                    activeAppState.showSafetySheet = true
                }
                Button("Welcome & Full Disk Access Guide…") {
                    activeAppState.showOnboarding = true
                }
                Divider()
                Button("Privacy Policy…") {
                    openWindow(id: "privacy")
                }
                Button("Terms of Use…") {
                    openWindow(id: "terms")
                }
                Divider()
                Button(rootAppState.l("About Reclaim")) {
                    openWindow(id: "about")
                }
            }
        }

        Window(rootAppState.l("About Reclaim"), id: "about") {
            AboutView()
                .environment(rootAppState)
                .environment(sharedServices)
                .preferredColorScheme(sharedServices.appearanceMode.colorScheme)
        }
        .windowResizability(.contentSize)

        Window("Privacy Policy", id: "privacy") {
            PrivacyView()
                .environment(rootAppState)
                .environment(sharedServices)
                .preferredColorScheme(sharedServices.appearanceMode.colorScheme)
        }
        .windowResizability(.contentSize)

        Window("Terms of Use", id: "terms") {
            TermsView()
                .environment(rootAppState)
                .environment(sharedServices)
                .preferredColorScheme(sharedServices.appearanceMode.colorScheme)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environment(rootAppState)
                .environment(sharedServices)
                .preferredColorScheme(sharedServices.appearanceMode.colorScheme)
        }

        MenuBarExtra {
            MenuBarView()
                .environment(rootAppState)
                .environment(sharedServices)
                .preferredColorScheme(sharedServices.appearanceMode.colorScheme)
        } label: {
            Label {
                Text(rootAppState.menuBarLabel)
            } icon: {
                Image(nsImage: ReclaimBrandIcon.menuBarTemplateImage())
            }
        }
        .menuBarExtraStyle(.window)
    }

    private func chooseFolderAndScan() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = activeAppState.l("Scan Folder")
        panel.message = "Select a folder or volume to analyze disk usage."
        if panel.runModal() == .OK, let url = panel.url {
            activeAppState.startScan(path: url.path)
        }
    }
}
