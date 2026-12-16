import AppKit
import CleanupPlanner
import PlatformAbstraction
import ScannerCore
import SwiftUI

// MARK: - Onboarding View

struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var step: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 14) {
                ReclaimAppIconView(size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(appState.l("Welcome to Reclaim"))
                        .font(.title.bold())
                    Text("Understand your Mac’s storage and reclaim space safely.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("Step \(step + 1) of 2")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.quaternary.opacity(0.6), in: Capsule())
            }
            .padding(24)

            Divider()

            if step == 0 {
                privacyAndSafetyStep
            } else {
                fullDiskAccessStep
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
                            appState.showSafetySheet = true
                        }
                        .buttonStyle(.reclaimLink)

                        Text("•")
                            .foregroundStyle(.tertiary)

                        Button("Privacy Policy") {
                            openWindow(id: "privacy")
                        }
                        .buttonStyle(.reclaimLink)

                        Text("•")
                            .foregroundStyle(.tertiary)

                        Button("Terms of Use") {
                            openWindow(id: "terms")
                        }
                        .buttonStyle(.reclaimLink)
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
                        appState.showOnboarding = false
                        dismiss()
                    }
                    .buttonStyle(.reclaimPrimary)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .frame(width: 640, height: 480)
        .onAppear {
            Task { await appState.refreshVolumesAndPermissions() }
        }
    }

    private var privacyAndSafetyStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Designed Around Trust & Reversibility")
                .font(.headline)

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

            Spacer()
        }
        .padding(24)
    }

    private var fullDiskAccessStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: statusIcon)
                    .font(.system(size: 28))
                    .foregroundStyle(statusColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.l("Full Disk Access"))
                        .font(.headline)
                    Text(statusTitle)
                        .font(.subheadline)
                        .foregroundStyle(statusColor)
                }
                Spacer()
                Button("Check Again") {
                    Task { await appState.refreshVolumesAndPermissions() }
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }
            .padding(14)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))

            Text("Why Reclaim asks for Full Disk Access:")
                .font(.subheadline.weight(.semibold))

            Text("macOS protects folders like Mail, Safari, Messages, Time Machine preferences, and other users’ caches. Without Full Disk Access, Reclaim works cleanly in Limited Mode on your Home folder and shows any unreadable areas as transparent gaps in the map.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                Text("1. Click “Open System Settings” below.")
                Text("2. Under Privacy & Security → Full Disk Access, toggle Reclaim (or Terminal if running via swift run) on.")
                Text("3. Return here and click “Check Again”.")
            }
            .font(.callout)
            .foregroundStyle(.secondary)

            HStack {
                Button {
                    appState.permissionsProvider.openFullDiskAccessSettings()
                } label: {
                    Label("Open System Settings", systemImage: "gear")
                }
                .buttonStyle(.reclaimPrimary)

                if appState.fdaStatus != .granted {
                    Text("Or proceed in Limited Mode anytime.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding(24)
    }

    private func onboardingPillar(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundStyle(color)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("What Reclaim Never Touches")
                        .font(.title3.bold())
                    Text("Non-negotiable compiled-in protections enforced before every cleanup action.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.reclaimSecondary)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(SafetyGuard.protectedAreasDocumentation) { area in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: area.category.systemImage)
                                    .foregroundStyle(.red)
                                Text(area.title)
                                    .font(.headline)
                                Spacer()
                                Text("Hard Blocked")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(.red.opacity(0.12), in: Capsule())
                            }

                            Text(area.description)
                                .font(.callout)
                                .foregroundStyle(.secondary)

                            FlowLayoutPaths(paths: area.pathPatterns)
                        }
                        .padding(14)
                        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 640, height: 540)
    }
}

private struct FlowLayoutPaths: View {
    let paths: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(paths, id: \.self) { pattern in
                Text(pattern)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.background, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(.quaternary, lineWidth: 1)
                    )
            }
        }
    }
}

// MARK: - Unreadable Areas Sheet

struct UnreadableAreasSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    private var areas: [UnreadableArea] {
        let all = appState.scanTree?.unreadableAreas ?? []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        return all.filter {
            $0.path.localizedCaseInsensitiveContains(trimmed) ||
            $0.reason.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "eye.slash.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unreadable Areas (\(appState.scanTree?.unreadableAreas.count ?? 0))")
                        .font(.title3.bold())
                    Text("Gaps in the map that macOS prevented Reclaim from reading.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if appState.fdaStatus != .granted {
                    Button("Open Full Disk Access") {
                        appState.permissionsProvider.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.reclaimPrimary)
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.reclaimSecondary)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)

            Divider()

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Filter unreadable paths…", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(10)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            List(areas) { area in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(area.path)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                        Text(area.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reveal") {
                        appState.permissionsProvider.revealInFileBrowser(path: area.path)
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }
                .padding(.vertical, 3)
            }
        }
        .frame(width: 660, height: 500)
    }
}

// MARK: - Exclusions Sheet

struct ExclusionsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var newPattern: String = ""

    private let suggestedPresets = [".git", "node_modules", "*.photoslibrary", "TimeMachine.backups"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scan Exclusions")
                        .font(.title3.bold())
                    Text("Paths, folder names, or glob patterns skipped during future scans.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.reclaimSecondary)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TextField("Path or glob (e.g. /Users/me/Archive or *.iso)", text: $newPattern)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { addPattern() }

                    Button("Add Pattern") { addPattern() }
                        .buttonStyle(.reclaimPrimary)
                        .disabled(newPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Choose Folder…") { chooseFolder() }
                        .buttonStyle(.reclaimSecondary)
                }

                HStack(spacing: 6) {
                    Text("Quick presets:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(suggestedPresets, id: \.self) { preset in
                        Button(preset) {
                            addExplicit(preset)
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                    }
                }
            }
            .padding(16)

            Divider()

            if appState.exclusions.isEmpty {
                ContentUnavailableView(
                    "No Exclusions Configured",
                    systemImage: "line.3.horizontal.decrease.circle",
                    description: Text("Add paths or patterns above to exclude them from scans.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(appState.exclusions, id: \.self) { item in
                        HStack {
                            Text(item)
                                .font(.system(.callout, design: .monospaced))
                            Spacer()
                            Button(role: .destructive) {
                                appState.exclusions.removeAll { $0 == item }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.reclaimGhost)
                        }
                    }
                }
            }
        }
        .frame(width: 600, height: 460)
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
