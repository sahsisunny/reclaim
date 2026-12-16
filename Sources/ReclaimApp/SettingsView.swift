import AppKit
import CleanupPlanner
import PlatformAbstraction
import RulesEngine
import ScannerCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(SharedReclaimServices.self) private var shared

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label(appState.l("General"), systemImage: "gear")
                }

            thresholdsAndExclusionsTab
                .tabItem {
                    Label(appState.l("Rules"), systemImage: "slider.horizontal.3")
                }

            monitoringTab
                .tabItem {
                    Label(appState.l("Monitoring"), systemImage: "bell.badge")
                }

            privacyAndDiagnosticsTab
                .tabItem {
                    Label(appState.l("Permissions"), systemImage: "lock.shield")
                }

            updatesTab
                .tabItem {
                    Label(appState.l("Updates"), systemImage: "arrow.triangle.2.circlepath")
                }

            PrivacyView(embeddedInSettings: true)
                .environment(appState)
                .tabItem {
                    Label(appState.l("Privacy"), systemImage: "hand.raised.fill")
                }

            TermsView(embeddedInSettings: true)
                .environment(appState)
                .tabItem {
                    Label(appState.l("Terms"), systemImage: "doc.text.fill")
                }

            AboutView(embeddedInSettings: true)
                .environment(appState)
                .tabItem {
                    Label(appState.l("About"), systemImage: "info.circle.fill")
                }
        }
        .frame(width: 680, height: 560)
        .sheet(isPresented: Binding(
            get: { appState.showExclusionsSheet },
            set: { appState.showExclusionsSheet = $0 }
        )) {
            ExclusionsSheet()
                .environment(appState)
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        @Bindable var bindableState = appState
        return Form {
            Section(appState.l("Appearance")) {
                Picker("Theme", selection: $bindableState.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.systemImage).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Chart Color Palette", selection: $bindableState.colorPalette) {
                    ForEach(ColorPaletteMode.allCases) { palette in
                        Label(palette.displayName, systemImage: palette.systemImage).tag(palette)
                    }
                }
            }

            Section(appState.l("Language")) {
                Picker(appState.l("Language"), selection: $bindableState.appLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Label(lang.displayName, systemImage: lang.systemImage).tag(lang)
                    }
                }
                Text("Switching language updates sidebar headings, toolbar actions, risk badges, and Settings tabs immediately.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(appState.l("Storage Units")) {
                Picker("Size Display", selection: $bindableState.sizeUnitStyle) {
                    ForEach(SizeUnitStyle.allCases) { style in
                        Label(style.displayName, systemImage: style.systemImage).tag(style)
                    }
                }
                Text("Decimal (GB) matches macOS Finder and Apple storage settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Performance & Resource Limits") {
                let totalCores = max(1, ProcessInfo.processInfo.activeProcessorCount)
                let ramFormatted = ByteFormatting.format(ProcessInfo.processInfo.physicalMemory, unitStyle: .binary)
                LabeledContent("Detected Hardware", value: "\(totalCores) CPU cores • \(ramFormatted) RAM")

                Picker("CPU & Memory Mode", selection: $bindableState.scanResourceMode) {
                    ForEach(ScanResourceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                if appState.scanResourceMode == .custom {
                    Stepper(
                        "Scanner Threads: \(appState.customMaxConcurrency) of \(totalCores) cores",
                        value: $bindableState.customMaxConcurrency,
                        in: 1...totalCores
                    )

                    Picker("CPU Priority", selection: $bindableState.customScanQoS) {
                        Text("Background (Lowest CPU impact)").tag(ScanQoS.background)
                        Text("Utility (Smooth multitasking)").tag(ScanQoS.utility)
                        Text("User Initiated (Faster scans)").tag(ScanQoS.userInitiated)
                    }

                    Picker("Live Map Refresh (Memory)", selection: $bindableState.customLiveMapMode) {
                        ForEach(LiveMapRefreshMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                } else {
                    HStack {
                        Text("Active profile: \(shared.effectiveMaxConcurrency) threads • \(qosLabel(shared.effectiveScanQoS)) • \(String(format: "%.2g", shared.effectivePartialTreeInterval))s refresh")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Customize…") {
                            appState.customMaxConcurrency = shared.effectiveMaxConcurrency
                            appState.customScanQoS = shared.effectiveScanQoS
                            appState.scanResourceMode = .custom
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    }
                }

                Toggle("Automatically scan startup volume on launch", isOn: $bindableState.autoScanOnLaunch)
                Text("Off by default so opening Reclaim uses minimal CPU and memory until you start a scan.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - Rules Tab (`CR-7`)

    private var thresholdsAndExclusionsTab: some View {
        @Bindable var bindableState = appState
        @Bindable var bindableShared = shared
        return Form {
            Section("Smart Category Thresholds") {
                Stepper(
                    "Large File Threshold: \(appState.largeFileThresholdMB) MB",
                    value: $bindableState.largeFileThresholdMB,
                    in: 50...10_000,
                    step: 50
                )

                Stepper(
                    "Old & Unused Threshold: \(appState.oldFileThresholdDays) days",
                    value: $bindableState.oldFileThresholdDays,
                    in: 30...1_095,
                    step: 30
                )
            }

            Section("Exclusions & Ignored Paths") {
                HStack {
                    Text("\(appState.exclusions.count) scan exclusion\(appState.exclusions.count == 1 ? "" : "s") configured")
                    Spacer()
                    Button("Manage Exclusions…") {
                        appState.showExclusionsSheet = true
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }

                if !appState.ignoredPaths.isEmpty {
                    HStack {
                        Text("\(appState.ignoredPaths.count) permanently ignored path\(appState.ignoredPaths.count == 1 ? "" : "s")")
                        Spacer()
                        Menu("Manage Ignored") {
                            ForEach(appState.ignoredPaths.sorted(), id: \.self) { path in
                                Button("Un-ignore \(path)") {
                                    appState.unignorePath(path)
                                }
                            }
                        }
                    }
                }
            }

            Section("Signed Rule Pack") {
                HStack {
                    Text("Active Version")
                    Spacer()
                    Text("v\(shared.rulePack.version) (\(shared.rulePack.rules.count) rules)")
                        .foregroundStyle(.secondary)
                    rulePackSignatureBadge
                }

                HStack {
                    TextField("Rule Pack Update URL", text: $bindableShared.rulePackFeedURLString)
                        .textFieldStyle(.roundedBorder)
                    if shared.rulePackFeedURLString.trimmingCharacters(in: .whitespacesAndNewlines) != SharedReclaimServices.defaultRulePackFeedURLString {
                        Button("Reset") {
                            shared.resetRulePackFeedURL()
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    }
                }

                HStack {
                    Button("Import Signed Rule Pack…") {
                        importSignedRulePack()
                    }
                    .buttonStyle(.reclaimSecondary)
                    .disabled(shared.isUpdatingRulePack)

                    Button {
                        Task {
                            let msg = await shared.fetchRulePackUpdates()
                            appState.showToast(msg)
                        }
                    } label: {
                        if shared.isUpdatingRulePack {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Fetch Rule Updates…")
                        }
                    }
                    .buttonStyle(.reclaimPrimary)
                    .disabled(shared.isUpdatingRulePack)
                }

                if let statusMsg = shared.rulePackStatusMessage {
                    Text(statusMsg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var rulePackSignatureBadge: some View {
        let label: String
        let color: Color
        let icon: String
        switch shared.rulePackSignatureStatus {
        case .verified:
            label = "Verified Ed25519"
            color = .green
            icon = "checkmark.seal.fill"
        case .unsigned:
            label = "Unsigned"
            color = .orange
            icon = "exclamationmark.triangle.fill"
        case .invalidSignature:
            label = "Invalid"
            color = .red
            icon = "xmark.seal.fill"
        }

        return Label(label, systemImage: icon)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
    }

    // MARK: - Monitoring Tab (`MH-2`, `MH-3`)

    private var monitoringTab: some View {
        @Bindable var monitor = shared.monitoringManager
        return Form {
            Section("Low-Disk Space Notifications") {
                Toggle("Notify when startup volume free space drops below threshold", isOn: $monitor.lowDiskNotificationsEnabled)

                Stepper(
                    "Low-Disk Threshold: \(monitor.lowDiskThresholdGB) GB",
                    value: $monitor.lowDiskThresholdGB,
                    in: 1...500,
                    step: 5
                )

                HStack {
                    Button("Test Low-Disk Notification") {
                        Task {
                            let result = await shared.testLowDiskNotification()
                            appState.showToast(result)
                        }
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                    Spacer()
                    if let startup = shared.startupVolume {
                        Text("Current free: \(appState.formatBytes(startup.availableBytes))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let note = monitor.notificationStatusNote {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Scheduled Background Quick Scans") {
                Toggle("Periodically scan cleanup hotspots in the background", isOn: $monitor.scheduledQuickScanEnabled)

                Stepper(
                    "Scan Interval: Every \(monitor.scanIntervalHours) hour\(monitor.scanIntervalHours == 1 ? "" : "s")",
                    value: $monitor.scanIntervalHours,
                    in: 1...168,
                    step: 1
                )

                Text("Hotspots: ~/Library/Caches, ~/Downloads, ~/Library/Developer, and ~/.Trash. Updates the Menu Bar and WidgetKit savings snapshot.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Button {
                        Task {
                            let bytes = await shared.runQuickScanNow()
                            appState.showToast("Quick scan found \(appState.formatBytes(bytes)) safe reclaimable")
                        }
                    } label: {
                        if monitor.isRunningQuickScan {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Scanning Hotspots…")
                            }
                        } else {
                            Text("Run Quick Scan Now")
                        }
                    }
                    .buttonStyle(.reclaimPrimary)
                    .disabled(monitor.isRunningQuickScan)

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        if let last = monitor.lastScheduledScanAt {
                            Text("Last scan: \(last.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text("Safe reclaimable: \(appState.formatBytes(monitor.lastQuickScanReclaimableBytes))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(monitor.lastQuickScanReclaimableBytes > 0 ? .green : .secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - Permissions & Helper Tab (`ON-4`)

    private var privacyAndDiagnosticsTab: some View {
        Form {
            Section(appState.l("Full Disk Access")) {
                HStack {
                    Image(systemName: appState.fdaStatus == .granted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .foregroundStyle(appState.fdaStatus == .granted ? .green : .orange)
                    Text(appState.fdaStatus == .granted ? "Full Disk Access Granted" : "Running in Limited Mode")
                    Spacer()
                    Button("Check Again") {
                        Task { await appState.refreshVolumesAndPermissions() }
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                    Button("System Settings") {
                        appState.permissionsProvider.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.reclaimPrimary)
                    .controlSize(.small)
                }
            }

            Section("Privileged Admin Helper (Optional)") {
                HStack(spacing: 10) {
                    helperStatusBadge
                    Spacer()
                    Button("Refresh") {
                        Task { await shared.refreshPrivilegedHelperStatus() }
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)

                    if shared.privilegedHelperStatus == .enabled {
                        Button("Disable Helper", role: .destructive) {
                            Task {
                                let msg = await shared.disablePrivilegedHelper()
                                appState.showToast(msg)
                            }
                        }
                        .buttonStyle(.reclaimDestructive)
                        .controlSize(.small)
                    } else {
                        Button("Enable Admin Helper") {
                            Task {
                                let msg = await shared.enablePrivilegedHelper()
                                appState.showToast(msg)
                            }
                        }
                        .buttonStyle(.reclaimPrimary)
                        .controlSize(.small)
                    }
                }

                Text("Used only when you explicitly request deleting local APFS Time Machine snapshots or retrying permission-denied items.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let helperMsg = shared.privilegedHelperMessage {
                    Text(helperMsg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Audit Log & Diagnostics") {
                HStack {
                    Text("Action Audit Log (\(appState.actionLog.count) entries)")
                    Spacer()
                    Button("Export CSV…") { appState.exportActionLogCSV() }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    Button("Export JSON…") { appState.exportActionLogJSON() }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                }

                HStack {
                    Text("Redacted Support Diagnostics")
                    Spacer()
                    Button("Export Redacted JSON…") {
                        appState.exportRedactedDiagnostics()
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }
                Text("Redacted diagnostics omit all user file paths, filenames, and personal identifiers.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            Task { await shared.refreshPrivilegedHelperStatus() }
        }
    }

    private var helperStatusBadge: some View {
        let color: Color
        let icon: String
        switch shared.privilegedHelperStatus {
        case .enabled:
            color = .green
            icon = "checkmark.shield.fill"
        case .requiresApproval:
            color = .orange
            icon = "exclamationmark.triangle.fill"
        case .notInstalled:
            color = .secondary
            icon = "shield"
        case .unavailable:
            color = .secondary
            icon = "shield.slash"
        }
        return Label(shared.privilegedHelperStatus.displayName, systemImage: icon)
            .font(.callout.weight(.medium))
            .foregroundStyle(color)
    }

    // MARK: - Updates Tab (`6.9`)

    private var updatesTab: some View {
        @Bindable var bindableShared = shared
        return Form {
            Section("Software Updates (Sparkle Appcast)") {
                Picker("Update Channel", selection: $bindableShared.updateChannel) {
                    ForEach(UpdateChannel.allCases) { channel in
                        Text(channel.displayName).tag(channel)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    TextField("Appcast XML URL", text: $bindableShared.appcastURLString)
                        .textFieldStyle(.roundedBorder)
                    if shared.appcastURLString.trimmingCharacters(in: .whitespacesAndNewlines) != SharedReclaimServices.defaultAppcastURLString {
                        Button("Reset") {
                            shared.resetAppcastURL()
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    }
                }

                HStack {
                    Text("Current Version: v\(ReclaimAppMetadata.marketingVersion) (\(ReclaimAppMetadata.buildNumber))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        Task { await shared.checkForUpdates() }
                    } label: {
                        if shared.isCheckingForUpdates {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Checking…")
                            }
                        } else {
                            Text("Check for Updates")
                        }
                    }
                    .buttonStyle(.reclaimPrimary)
                    .disabled(shared.isCheckingForUpdates)
                }

                if let msg = shared.updateCheckMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let info = shared.latestUpdateInfo {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Latest on \(info.channel.displayName): v\(info.version)")
                                .font(.callout.weight(.semibold))
                            Spacer()
                            if info.isNewer {
                                Text("Update Available")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.green)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.green.opacity(0.14), in: Capsule())
                            }
                        }
                        if !info.releaseNotes.isEmpty {
                            Text(info.releaseNotes)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let url = URL(string: info.downloadURL), !info.downloadURL.isEmpty {
                            Link(info.isNewer ? "Download Update…" : "Download Package…", destination: url)
                                .font(.caption)
                        }
                    }
                    .padding(8)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - Helpers

    private func qosLabel(_ qos: ScanQoS) -> String {
        switch qos {
        case .background: "Background QoS"
        case .utility: "Utility QoS"
        case .userInitiated: "User Initiated QoS"
        }
    }

    private func importSignedRulePack() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.prompt = "Import Rule Pack"
        panel.message = "Select an Ed25519-signed Reclaim rule pack (.json)."
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task {
            let msg = await shared.importRulePack(from: url)
            appState.showToast(msg)
        }
    }
}
