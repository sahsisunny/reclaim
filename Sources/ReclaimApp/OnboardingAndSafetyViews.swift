import AppKit
import CleanupPlanner
import PlatformAbstraction
import ScannerCore
import SwiftUI

// MARK: - Onboarding View

struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var step: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            ReclaimControlBar {
                HStack(spacing: 14) {
                    ReclaimAppIconView(size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.l("Welcome to Reclaim"))
                            .font(ReclaimTypography.pageTitle)
                        Text("Understand your Mac’s storage and reclaim space safely.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ReclaimStatusPill(text: "Step \(step + 1) of 2", tint: .accentColor)
                }
            }

            ReclaimPageScrollView {
                if step == 0 {
                    privacyAndSafetyStep
                } else {
                    fullDiskAccessStep
                }
            }

            Divider()

            // Footer controls
            HStack {
                if step == 1 {
                    Button("Back") {
                        step = 0
                    }
                    .buttonStyle(.reclaimSecondary)
                } else {
                    HStack(spacing: 6) {
                        Button("What Reclaim Never Touches") {
                            appState.openInPage(.safety)
                        }
                        .buttonStyle(.reclaimLink)

                        Text("•")
                            .foregroundStyle(.tertiary)

                        Button("Privacy Policy") {
                            NSWorkspace.shared.open(ReclaimAppMetadata.privacyURL)
                        }
                        .buttonStyle(.reclaimLink)
                        .help(ReclaimAppMetadata.privacyURL.absoluteString)

                        Text("•")
                            .foregroundStyle(.tertiary)

                        Button("Terms of Use") {
                            NSWorkspace.shared.open(ReclaimAppMetadata.termsURL)
                        }
                        .buttonStyle(.reclaimLink)
                        .help(ReclaimAppMetadata.termsURL.absoluteString)
                    }
                    .controlSize(.small)
                }

                Spacer()

                if step == 0 {
                    Button(appState.l("Continue")) {
                        step = 1
                    }
                    .buttonStyle(.reclaimPrimary)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(appState.fdaStatus == .granted ? appState.l("Get Started") : "Continue in Limited Mode") {
                        appState.hasCompletedOnboarding = true
                        appState.sidebarSelection = .home
                    }
                    .buttonStyle(.reclaimPrimary)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .background(.bar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            Task { await appState.refreshVolumesAndPermissions() }
        }
    }

    private var privacyAndSafetyStep: some View {
        ReclaimSectionCard(
            icon: "checkmark.shield.fill",
            tint: .blue,
            title: "Designed Around Trust & Reversibility",
            subtitle: "100% offline processing with built-in safeguards."
        ) {
            VStack(alignment: .leading, spacing: 12) {
                onboardingPillar(
                    icon: "lock.shield",
                    color: .blue,
                    title: "100% Local — Zero Telemetry",
                    detail: "All disk scanning, duplicate hashing, and cleanup planning happen locally on your Mac. No file paths or metadata ever leave your device."
                )

                onboardingPillar(
                    icon: "trash.slash",
                    color: .green,
                    title: "Trash First, with Undo",
                    detail: "Reclaim defaults to moving items to Trash and records a receipt so you can restore anything immediately with one click."
                )

                onboardingPillar(
                    icon: "hand.raised.fill",
                    color: .orange,
                    title: "Never Touches System Files",
                    detail: "A compiled-in Safety Guard blocks macOS system files, SIP directories, Photos/Music/Mail databases, and currently open files."
                )
            }
        }
    }

    private var fullDiskAccessStep: some View {
        ReclaimSectionCard(
            icon: statusIcon,
            tint: statusColor,
            title: appState.l("Full Disk Access"),
            subtitle: statusTitle
        ) {
            Button("Check Again") {
                Task { await appState.refreshVolumesAndPermissions() }
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                Text("Why Reclaim asks for Full Disk Access:")
                    .font(ReclaimTypography.sectionTitle)

                Text("macOS protects folders like Mail, Safari, Messages, Time Machine preferences, and other users’ caches. Without Full Disk Access, Reclaim works cleanly in Limited Mode on your Home folder and shows any unreadable areas as transparent gaps in the map.")
                    .font(ReclaimTypography.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    Text("1. Click “Open System Settings” below.")
                    Text("2. Under Privacy & Security → Full Disk Access, toggle Reclaim (or Terminal if running via swift run) on.")
                    Text("3. Return here and click “Check Again”.")
                }
                .font(ReclaimTypography.body)
                .foregroundStyle(.secondary)
                .reclaimRowSurface()

                HStack {
                    Button {
                        appState.permissionsProvider.openFullDiskAccessSettings()
                    } label: {
                        Label("Open System Settings", systemImage: "gear")
                    }
                    .buttonStyle(.reclaimPrimary)

                    if appState.fdaStatus != .granted {
                        Text("Or proceed in Limited Mode anytime.")
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func onboardingPillar(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(ReclaimTypography.sectionTitle)
                Text(detail)
                    .font(ReclaimTypography.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .reclaimRowSurface()
    }

    private var statusIcon: String {
        switch appState.fdaStatus {
        case .granted: "checkmark.shield.fill"
        case .denied: "exclamationmark.shield.fill"
        case .unknown: "questionmark.shield"
        }
    }

    private var statusColor: Color {
        switch appState.fdaStatus {
        case .granted: .green
        case .denied: .orange
        case .unknown: .secondary
        }
    }

    private var statusTitle: String {
        switch appState.fdaStatus {
        case .granted: "Granted — Full disk visibility enabled"
        case .denied: "Not Granted — Running in Limited Mode"
        case .unknown: "Status Unknown — Check Privacy & Security"
        }
    }
}

// MARK: - Safety Guard Transparency Sheet (CR-9)

struct SafetyProtectedAreasView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        ReclaimPageScrollView {
            ReclaimBanner(
                icon: "shield.lefthalf.filled.badge.checkmark",
                tint: .green,
                title: "What Reclaim Never Touches",
                message: "Non-negotiable compiled-in protections enforced before every cleanup action."
            )

            ForEach(SafetyGuard.protectedAreasDocumentation) { area in
                ReclaimSectionCard(
                    icon: area.category.systemImage,
                    tint: .red,
                    title: area.title,
                    subtitle: area.description
                ) {
                    ReclaimStatusPill(text: "Hard Blocked", tint: .red)
                } content: {
                    FlowLayoutPaths(paths: area.pathPatterns)
                }
            }
        }
    }
}

private struct FlowLayoutPaths: View {
    let paths: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(paths, id: \.self) { pattern in
                Text(pattern)
                    .font(ReclaimTypography.secondaryMono)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.26), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                    )
            }
        }
    }
}

// MARK: - Unreadable Areas Sheet

struct UnreadableAreasSheet: View {
    @Environment(AppState.self) private var appState

    private var areas: [UnreadableArea] {
        appState.scanTree?.unreadableAreas ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            ReclaimControlBar {
                HStack(spacing: 12) {
                    Text("\(areas.count) protected or permission-restricted paths skipped during scan.")
                        .font(ReclaimTypography.body)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if appState.fdaStatus != .granted {
                        Button("Open Full Disk Access") {
                            appState.permissionsProvider.openFullDiskAccessSettings()
                        }
                        .buttonStyle(.reclaimPrimary)
                        .controlSize(.small)
                    }
                }
            }

            if areas.isEmpty {
                ReclaimPageScrollView {
                    ContentUnavailableView(
                        "No Unreadable Areas",
                        systemImage: "checkmark.shield",
                        description: Text("No unreadable directories were recorded in the active scan.")
                    )
                    .padding(.top, 40)
                }
            } else {
                ReclaimPageScrollView {
                    ReclaimSectionCard(
                        icon: "eye.slash.fill",
                        tint: .orange,
                        title: "Skipped Areas (\(areas.count))",
                        subtitle: "Directories macOS prevented Reclaim from enumerating."
                    ) {
                        LazyVStack(spacing: 8) {
                            ForEach(areas) { area in
                                HStack(alignment: .center, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(area.path)
                                            .font(ReclaimTypography.bodyMono)
                                            .textSelection(.enabled)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Text(area.reason)
                                            .font(ReclaimTypography.secondary)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Reveal") {
                                        appState.permissionsProvider.revealInFileBrowser(path: area.path)
                                    }
                                    .buttonStyle(.reclaimSecondary)
                                    .controlSize(.small)
                                }
                                .reclaimRowSurface()
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Exclusions View

struct ExclusionsSheet: View {
    @Environment(AppState.self) private var appState
    @State private var newPattern: String = ""

    private let suggestedPresets = [".git", "node_modules", "*.photoslibrary", "TimeMachine.backups"]

    var body: some View {
        VStack(spacing: 0) {
            ReclaimControlBar {
                HStack(spacing: 10) {
                    TextField("Path or glob (e.g. /Users/me/Archive or *.iso)", text: $newPattern)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { addPattern() }

                    Button("Add Pattern") { addPattern() }
                        .buttonStyle(.reclaimPrimary)
                        .controlSize(.small)
                        .disabled(newPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Choose Folder…") { chooseFolder() }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                }

                HStack(spacing: 6) {
                    Text("Quick presets:")
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                    ForEach(suggestedPresets, id: \.self) { preset in
                        Button(preset) {
                            addExplicit(preset)
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.mini)
                    }
                    Spacer()
                }
            }

            if appState.exclusions.isEmpty {
                ReclaimPageScrollView {
                    ContentUnavailableView(
                        "No Exclusions Configured",
                        systemImage: "line.3.horizontal.decrease.circle",
                        description: Text("Add paths or patterns above to exclude them from future scans.")
                    )
                    .padding(.top, 40)
                }
            } else {
                ReclaimPageScrollView {
                    ReclaimSectionCard(
                        icon: "line.3.horizontal.decrease.circle.fill",
                        tint: .teal,
                        title: "Active Exclusions (\(appState.exclusions.count))",
                        subtitle: "Paths, folder names, and glob patterns skipped during future scans."
                    ) {
                        LazyVStack(spacing: 8) {
                            ForEach(appState.exclusions, id: \.self) { item in
                                HStack {
                                    Text(item)
                                        .font(ReclaimTypography.bodyMono)
                                    Spacer()
                                    Button(role: .destructive) {
                                        appState.exclusions.removeAll { $0 == item }
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.reclaimGhost)
                                    .controlSize(.small)
                                }
                                .reclaimRowSurface()
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func addPattern() {
        let trimmed = newPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addExplicit(trimmed)
        newPattern = ""
    }

    private func addExplicit(_ pattern: String) {
        guard !appState.exclusions.contains(pattern) else { return }
        appState.exclusions.append(pattern)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Exclude"
        if panel.runModal() == .OK {
            for url in panel.urls {
                addExplicit(url.path)
            }
        }
    }
}
