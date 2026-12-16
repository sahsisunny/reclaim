import AppKit
import CleanupPlanner
import PlatformAbstraction
import RulesEngine
import ScannerCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Restructured Settings Sections

private enum SettingsSectionTab: String, CaseIterable, Identifiable {
    case appearance
    case scanning
    case rules
    case monitoring
    case securityAndUpdates

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .appearance: "paintbrush.fill"
        case .scanning: "cpu.fill"
        case .rules: "checkmark.seal.fill"
        case .monitoring: "bell.badge.fill"
        case .securityAndUpdates: "lock.shield.fill"
        }
    }

    @MainActor
    func title(using appState: AppState) -> String {
        switch self {
        case .appearance: appState.l("Appearance")
        case .scanning: appState.l("Scanning")
        case .rules: appState.l("Rules")
        case .monitoring: appState.l("Monitoring")
        case .securityAndUpdates: appState.l("Security & Updates")
        }
    }

    var subtitle: String {
        switch self {
        case .appearance:
            "Customize theme, chart palettes, and byte display units."
        case .scanning:
            "Balance scan speed vs. CPU & RAM usage, set smart thresholds, and manage exclusions."
        case .rules:
            "Inspect Ed25519-signed cleanup definitions, import packs, or fetch rule updates."
        case .monitoring:
            "Configure low-disk alerts and scheduled hotspot quick scans for Menu Bar & Widget."
        case .securityAndUpdates:
            "Manage Full Disk Access, optional Admin Helper, audit exports, and Sparkle updates."
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(SharedReclaimServices.self) private var shared
    @State private var selectedTab: SettingsSectionTab = .appearance

    var body: some View {
        VStack(spacing: 0) {
            settingsHeader

            ReclaimPageScrollView {
                sectionContent(for: selectedTab)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            Task {
                await shared.refreshPrivilegedHelperStatus()
            }
        }
    }

    // MARK: - Header & Navigation Rail

    private var settingsHeader: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 2) {
                    ForEach(SettingsSectionTab.allCases) { tab in
                        let isSelected = selectedTab == tab
                        Button {
                            selectedTab = tab
                        } label: {
                            Label(tab.title(using: appState), systemImage: tab.systemImage)
                                .font(ReclaimTypography.body.weight(isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity)
                                .background {
                                    if isSelected {
                                        Capsule()
                                            .fill(Color.accentColor)
                                    }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .frame(maxWidth: .infinity)
                .reclaimGlassCapsule()

                Text(selectedTab.subtitle)
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, ReclaimDesignTokens.pagePadding)
            .padding(.vertical, 12)
            .frame(maxWidth: ReclaimDesignTokens.pageMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .background(.bar)

            Divider()
        }
    }

    @ViewBuilder
    private func sectionContent(for tab: SettingsSectionTab) -> some View {
        switch tab {
        case .appearance:
            appearanceSection
        case .scanning:
            scanningAndPerformanceSection
        case .rules:
            cleanupRulesSection
        case .monitoring:
            monitoringSection
        case .securityAndUpdates:
            securityAndUpdatesSection
        }
    }

    // MARK: - 1. Appearance & Localization

    private var appearanceSection: some View {
        @Bindable var bindableState = appState
        return VStack(spacing: 16) {
            SettingsGlassCard(
                icon: "paintbrush.fill",
                tint: .accentColor,
                title: appState.l("Appearance"),
                subtitle: "Choose window theme and chart color accessibility."
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Theme")
                        .font(ReclaimTypography.bodyStrong)

                    HStack(spacing: 10) {
                        ForEach(AppearanceMode.allCases) { mode in
                            let active = appState.appearanceMode == mode
                            Button {
                                appState.appearanceMode = mode
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: mode.systemImage)
                                        .font(ReclaimTypography.body)
                                        .foregroundStyle(active ? Color.white : Color.accentColor)
                                    Text(mode.displayName)
                                        .font(ReclaimTypography.body.weight(active ? .semibold : .medium))
                                        .foregroundStyle(active ? Color.white : Color.primary)
                                    Spacer()
                                    if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(ReclaimTypography.secondary)
                                            .foregroundStyle(.white.opacity(0.95))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity)
                                .background(
                                    active ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary.opacity(0.32)),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(active ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider().opacity(0.45)

                    SettingsControlRow(
                        title: "Chart Color Palette",
                        detail: "Applies across Sunburst slices, Treemap tiles, and risk badges."
                    ) {
                        Picker("Chart Color Palette", selection: $bindableState.colorPalette) {
                            ForEach(ColorPaletteMode.allCases) { palette in
                                Label(palette.displayName, systemImage: palette.systemImage).tag(palette)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                }
            }

            SettingsGlassCard(
                icon: "internaldrive",
                tint: .accentColor,
                title: appState.l("Storage Units"),
                subtitle: "Choose Finder-style decimal (GB) or binary (GiB) byte formatting."
            ) {
                SettingsControlRow(
                    title: "Size Display",
                    detail: "Decimal (GB, 1000-based) matches macOS Finder and Apple Storage settings."
                ) {
                    Picker("Size Display", selection: $bindableState.sizeUnitStyle) {
                        ForEach(SizeUnitStyle.allCases) { style in
                            Label(style.displayName, systemImage: style.systemImage).tag(style)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }
            }
        }
    }

    // MARK: - 2. Scanning & Performance

    private var scanningAndPerformanceSection: some View {
        VStack(spacing: 16) {
            performanceResourceCard
            thresholdsCard
            exclusionsCard
        }
    }

    private var performanceResourceCard: some View {
        @Bindable var bindableState = appState
        let totalCores = max(1, ProcessInfo.processInfo.activeProcessorCount)
        let ramFormatted = ByteFormatting.format(ProcessInfo.processInfo.physicalMemory, unitStyle: .binary)

        return SettingsGlassCard(
            icon: "cpu.fill",
            tint: .accentColor,
            title: "CPU & Memory Limits",
            subtitle: "Detected hardware: \(totalCores) CPU cores • \(ramFormatted) RAM"
        ) {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: 10
                ) {
                    ForEach(ScanResourceMode.allCases) { mode in
                        let selected = appState.scanResourceMode == mode
                        Button {
                            if mode == .custom && appState.scanResourceMode != .custom {
                                appState.customMaxConcurrency = shared.effectiveMaxConcurrency
                                appState.customScanQoS = shared.effectiveScanQoS
                            }
                            appState.scanResourceMode = mode
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(resourceModeShortTitle(mode))
                                        .font(ReclaimTypography.bodyStrong)
                                        .foregroundStyle(selected ? .white : .primary)
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(ReclaimTypography.secondary)
                                            .foregroundStyle(.white)
                                    }
                                }
                                Text(resourceModeSummary(mode))
                                    .font(ReclaimTypography.secondary)
                                    .foregroundStyle(selected ? .white.opacity(0.88) : .secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary.opacity(0.32)),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if appState.scanResourceMode == .custom {
                    Divider().opacity(0.45)

                    SettingsControlRow(
                        title: "Scanner Threads",
                        detail: "Limit concurrent filesystem worker threads (1–\(totalCores) cores)."
                    ) {
                        Stepper(
                            "\(appState.customMaxConcurrency) of \(totalCores) cores",
                            value: $bindableState.customMaxConcurrency,
                            in: 1...totalCores
                        )
                        .monospacedDigit()
                    }

                    SettingsControlRow(
                        title: "CPU Priority (QoS)",
                        detail: "Controls scheduler priority while browsing or compiling."
                    ) {
                        Picker("CPU Priority", selection: $bindableState.customScanQoS) {
                            Text("Background (Lowest CPU)").tag(ScanQoS.background)
                            Text("Utility (Smooth Multitasking)").tag(ScanQoS.utility)
                            Text("User Initiated (Faster)").tag(ScanQoS.userInitiated)
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }

                    SettingsControlRow(
                        title: "Live Map Refresh (Memory)",
                        detail: "Controls how often partial trees are emitted during scans."
                    ) {
                        Picker("Live Map Refresh", selection: $bindableState.customLiveMapMode) {
                            ForEach(LiveMapRefreshMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                } else {
                    Text("Active profile: \(shared.effectiveMaxConcurrency) threads • \(qosLabel(shared.effectiveScanQoS)) • \(String(format: "%.2g", shared.effectivePartialTreeInterval))s live-map refresh")
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                }

                Divider().opacity(0.45)

                Toggle(isOn: $bindableState.autoScanOnLaunch) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automatically scan startup volume on launch")
                            .font(ReclaimTypography.bodyMedium)
                        Text("Off by default so opening Reclaim stays idle and uses minimal CPU & memory until you start a scan.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
            }
        }
    }

    private var thresholdsCard: some View {
        @Bindable var bindableState = appState
        return SettingsGlassCard(
            icon: "slider.horizontal.3",
            tint: .accentColor,
            title: "Smart Category Thresholds",
            subtitle: "Tune what appears inside Large Files and Old & Unused categories."
        ) {
            VStack(alignment: .leading, spacing: 14) {
                SettingsControlRow(
                    title: "Large File Threshold",
                    detail: "Minimum allocated file size flagged in Large Files."
                ) {
                    HStack(spacing: 8) {
                        Stepper(
                            "\(appState.largeFileThresholdMB) MB",
                            value: $bindableState.largeFileThresholdMB,
                            in: 50...10_000,
                            step: 50
                        )
                        .monospacedDigit()
                    }
                }

                HStack(spacing: 6) {
                    Text("Presets:")
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                    ForEach([250, 500, 1_000, 2_000], id: \.self) { preset in
                        Button("\(preset >= 1_000 ? "\(preset / 1_000) GB" : "\(preset) MB")") {
                            appState.largeFileThresholdMB = preset
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    }
                }

                Divider().opacity(0.45)

                SettingsControlRow(
                    title: "Old & Unused Threshold",
                    detail: "Flag files untouched longer than this number of days."
                ) {
                    Stepper(
                        "\(appState.oldFileThresholdDays) days",
                        value: $bindableState.oldFileThresholdDays,
                        in: 30...1_095,
                        step: 30
                    )
                    .monospacedDigit()
                }

                HStack(spacing: 6) {
                    Text("Presets:")
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                    ForEach([90, 180, 365, 730], id: \.self) { days in
                        Button(days >= 365 ? "\(days / 365) yr\(days >= 730 ? "s" : "")" : "\(days) days") {
                            appState.oldFileThresholdDays = days
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private var exclusionsCard: some View {
        SettingsGlassCard(
            icon: "line.3.horizontal.decrease.circle.fill",
            tint: .accentColor,
            title: "Exclusions & Ignored Paths",
            subtitle: "Skip folders or restore paths you previously chose to ignore forever."
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(appState.exclusions.count) scan exclusion\(appState.exclusions.count == 1 ? "" : "s") configured")
                            .font(ReclaimTypography.bodyMedium)
                        Text("Glob patterns and folders skipped during disk scans.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Manage Exclusions…") {
                        appState.openInPage(.exclusions)
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }

                Divider().opacity(0.45)

                if appState.ignoredPaths.isEmpty {
                    Text("No permanently ignored cleanup paths.")
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text("\(appState.ignoredPaths.count) permanently ignored path\(appState.ignoredPaths.count == 1 ? "" : "s")")
                            .font(ReclaimTypography.bodyMedium)
                        Spacer()
                        Menu("Manage Ignored") {
                            ForEach(appState.ignoredPaths.sorted(), id: \.self) { path in
                                Button("Un-ignore \(path)") {
                                    appState.unignorePath(path)
                                }
                            }
                        }
                        .fixedSize()
                    }
                }
            }
        }
    }

    // MARK: - 3. Cleanup Rules

    private var cleanupRulesSection: some View {
        @Bindable var bindableShared = shared
        return VStack(spacing: 16) {
            SettingsGlassCard(
                icon: "checkmark.seal.fill",
                tint: .accentColor,
                title: "Active Signed Rule Pack",
                subtitle: "Verified cleanup definitions powering Smart Review & risk tiers."
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Version \(shared.rulePack.version)")
                                .font(ReclaimTypography.sectionTitle)
                            Text("\(shared.rulePack.rules.count) active cleanup rules loaded")
                                .font(ReclaimTypography.secondary)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        rulePackSignatureBadge
                    }

                    Divider().opacity(0.45)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Rule Pack Feed URL")
                            .font(ReclaimTypography.secondary.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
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
                    }

                    HStack(spacing: 10) {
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
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Fetching Rules…")
                                }
                            } else {
                                Label("Fetch Rule Updates…", systemImage: "arrow.down.circle")
                            }
                        }
                        .buttonStyle(.reclaimPrimary)
                        .disabled(shared.isUpdatingRulePack)
                    }

                    if let statusMsg = shared.rulePackStatusMessage {
                        Text(statusMsg)
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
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
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.14), in: Capsule())
    }

    // MARK: - 4. Monitoring & Alerts

    private var monitoringSection: some View {
        @Bindable var monitor = shared.monitoringManager
        return VStack(spacing: 16) {
            SettingsGlassCard(
                icon: "bell.badge.fill",
                tint: .accentColor,
                title: "Low-Disk Space Notifications",
                subtitle: "Get alerted when startup drive free space falls below your safety margin."
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $monitor.lowDiskNotificationsEnabled) {
                        Text("Notify when startup volume free space drops below threshold")
                            .font(ReclaimTypography.bodyMedium)
                    }
                    .toggleStyle(.switch)

                    Divider().opacity(0.45)

                    SettingsControlRow(
                        title: "Low-Disk Threshold",
                        detail: shared.startupVolume.map { "Current free space: \(appState.formatBytes($0.availableBytes))" } ?? "Applies to startup volume"
                    ) {
                        Stepper(
                            "\(monitor.lowDiskThresholdGB) GB",
                            value: $monitor.lowDiskThresholdGB,
                            in: 1...500,
                            step: 5
                        )
                        .monospacedDigit()
                    }

                    HStack {
                        Button {
                            Task {
                                let result = await shared.testLowDiskNotification()
                                appState.showToast(result)
                            }
                        } label: {
                            Label("Test Low-Disk Notification", systemImage: "bell.and.waves.left.and.right")
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)

                        Spacer()
                    }

                    if let note = monitor.notificationStatusNote {
                        Text(note)
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            SettingsGlassCard(
                icon: "clock.arrow.2.circlepath",
                tint: .accentColor,
                title: "Scheduled Background Quick Scans",
                subtitle: "Lightweight hotspot checks powering the Menu Bar extra & WidgetKit snapshot."
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $monitor.scheduledQuickScanEnabled) {
                        Text("Periodically scan cleanup hotspots in the background")
                            .font(ReclaimTypography.bodyMedium)
                    }
                    .toggleStyle(.switch)

                    Divider().opacity(0.45)

                    SettingsControlRow(
                        title: "Scan Interval",
                        detail: "How frequently Reclaim refreshes hotspot reclaimable totals."
                    ) {
                        Stepper(
                            "Every \(monitor.scanIntervalHours) hr\(monitor.scanIntervalHours == 1 ? "" : "s")",
                            value: $monitor.scanIntervalHours,
                            in: 1...168,
                            step: 1
                        )
                        .monospacedDigit()
                    }

                    HStack(spacing: 6) {
                        Text("Hotspots:")
                            .font(ReclaimTypography.secondary.weight(.medium))
                            .foregroundStyle(.secondary)
                        ForEach(["~/Library/Caches", "~/Downloads", "~/Library/Developer", "~/.Trash"], id: \.self) { path in
                            Text(path)
                                .font(ReclaimTypography.secondaryMono)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }

                    Divider().opacity(0.45)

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
                                Label("Run Quick Scan Now", systemImage: "bolt.fill")
                            }
                        }
                        .buttonStyle(.reclaimPrimary)
                        .disabled(monitor.isRunningQuickScan)

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            if let last = monitor.lastScheduledScanAt {
                                Text("Last scan: \(last.formatted(date: .abbreviated, time: .shortened))")
                                    .font(ReclaimTypography.secondary)
                                    .foregroundStyle(.secondary)
                            }
                            Text("Safe reclaimable: \(appState.formatBytes(monitor.lastQuickScanReclaimableBytes))")
                                .font(ReclaimTypography.secondary.monospacedDigit().weight(.semibold))
                                .foregroundStyle(monitor.lastQuickScanReclaimableBytes > 0 ? .green : .secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 5. Security, Permissions & Updates

    private var securityAndUpdatesSection: some View {
        VStack(spacing: 16) {
            permissionsAndHelperCard
            auditAndDiagnosticsCard
            softwareUpdatesCard
        }
    }

    private var permissionsAndHelperCard: some View {
        SettingsGlassCard(
            icon: "lock.shield.fill",
            tint: .accentColor,
            title: "Permissions & Privileged Helper",
            subtitle: "Grant optional macOS access for full disk inspection and admin cleanup."
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: appState.fdaStatus == .granted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.title3)
                        .foregroundStyle(appState.fdaStatus == .granted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.l("Full Disk Access"))
                            .font(ReclaimTypography.bodyStrong)
                        Text(appState.fdaStatus == .granted ? "Granted — full visibility across Mail, Safari & system caches." : "Limited Mode — restricted folders appear transparently as gaps.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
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

                Divider().opacity(0.45)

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
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)

                if let helperMsg = shared.privilegedHelperMessage {
                    Text(helperMsg)
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private var auditAndDiagnosticsCard: some View {
        SettingsGlassCard(
            icon: "doc.text.magnifyingglass",
            tint: .accentColor,
            title: "Audit Log & Redacted Diagnostics",
            subtitle: "Export cleanup action receipts or anonymized support bundles."
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Action Audit Log (\(appState.actionLog.count) entries)")
                            .font(ReclaimTypography.bodyMedium)
                        Text("Local record of Trash moves, restores, moves, and archives.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Export CSV…") { appState.exportActionLogCSV() }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    Button("Export JSON…") { appState.exportActionLogJSON() }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                }

                Divider().opacity(0.45)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Redacted Support Diagnostics")
                            .font(ReclaimTypography.bodyMedium)
                        Text("Omits all user file paths, filenames, and personal identifiers.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Export Redacted JSON…") {
                        appState.exportRedactedDiagnostics()
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }
            }
        }
    }

    private var softwareUpdatesCard: some View {
        @Bindable var bindableShared = shared
        return SettingsGlassCard(
            icon: "arrow.triangle.2.circlepath.circle.fill",
            tint: .accentColor,
            title: "Software Updates (Sparkle Appcast)",
            subtitle: "Current Version: v\(ReclaimAppMetadata.marketingVersion) (Build \(ReclaimAppMetadata.buildNumber))"
        ) {
            VStack(alignment: .leading, spacing: 14) {
                SettingsControlRow(
                    title: "Update Channel",
                    detail: "Choose Stable releases or Beta pre-releases."
                ) {
                    Picker("Update Channel", selection: $bindableShared.updateChannel) {
                        ForEach(UpdateChannel.allCases) { channel in
                            Text(channel.displayName).tag(channel)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Appcast XML URL")
                        .font(ReclaimTypography.secondary.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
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
                }

                HStack {
                    Button {
                        Task { await shared.checkForUpdates() }
                    } label: {
                        if shared.isCheckingForUpdates {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Checking…")
                            }
                        } else {
                            Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.reclaimPrimary)
                    .disabled(shared.isCheckingForUpdates)

                    Spacer()

                    if let msg = shared.updateCheckMessage {
                        Text(msg)
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                }

                if let info = shared.latestUpdateInfo {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Latest on \(info.channel.displayName): v\(info.version)")
                                .font(ReclaimTypography.bodyStrong)
                            Spacer()
                            if info.isNewer {
                                Text("Update Available")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(.green.opacity(0.14), in: Capsule())
                            }
                        }
                        if !info.releaseNotes.isEmpty {
                            Text(info.releaseNotes)
                                .font(ReclaimTypography.secondary)
                                .foregroundStyle(.secondary)
                        }
                        if let url = URL(string: info.downloadURL), !info.downloadURL.isEmpty {
                            Link(info.isNewer ? "Download Update…" : "Download Package…", destination: url)
                                .font(ReclaimTypography.secondary.weight(.medium))
                        }
                    }
                    .padding(12)
                    .background((info.isNewer ? Color.green : Color.secondary).opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary, lineWidth: 1))
                }
            }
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
        return Label("Admin Helper: \(shared.privilegedHelperStatus.displayName)", systemImage: icon)
            .font(ReclaimTypography.bodyMedium)
            .foregroundStyle(color)
    }

    // MARK: - Helpers

    private func resourceModeShortTitle(_ mode: ScanResourceMode) -> String {
        switch mode {
        case .lowImpact: "Low Impact"
        case .balanced: "Balanced (Default)"
        case .fast: "Fast"
        case .custom: "Custom"
        }
    }

    private func resourceModeSummary(_ mode: ScanResourceMode) -> String {
        switch mode {
        case .lowImpact: "2 threads • Background QoS • Minimal CPU & memory"
        case .balanced: "Up to 4 threads • Utility QoS • Smooth multitasking"
        case .fast: "Uses more CPU cores for fastest full-volume scans"
        case .custom: "Configure thread count, CPU QoS, and live-map refresh"
        }
    }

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

// MARK: - Reusable Settings Glass Components

private struct SettingsGlassCard<Content: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ReclaimSectionCard(
            icon: icon,
            tint: tint,
            title: title,
            subtitle: subtitle
        ) {
            content()
        }
    }
}

private struct SettingsControlRow<Control: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ReclaimTypography.bodyMedium)
                Text(detail)
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            control()
        }
    }
}
