import SwiftUI

// MARK: - Privacy Policy View

struct PrivacyView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var embeddedInSettings: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heroBanner(
                    icon: "lock.shield.fill",
                    tint: .blue,
                    title: "Privacy Policy",
                    subtitle: "Effective December 16, 2026 • 100% Local Processing, Zero Telemetry • reclaim.sunnysahsi.com",
                    summary: "Reclaim analyzes your Mac’s storage exclusively on your device. Your file names, folder paths, scan snapshots, and cleanup logs never leave your computer."
                )

                LegalSectionCard(
                    icon: "desktopcomputer",
                    color: .blue,
                    title: "1. Local-Only Scanning & Analysis",
                    paragraphs: [
                        "All directory traversal, allocated-size accounting, SHA-256 duplicate hashing, rule evaluation, and System Data breakdowns run locally on your Mac.",
                        "Reclaim contains no third-party analytics SDKs, no crash-reporting uploaders, no advertising identifiers, and no background network telemetry."
                    ]
                )

                LegalSectionCard(
                    icon: "internaldrive.fill",
                    color: .teal,
                    title: "2. What Reclaim Stores on Your Mac",
                    paragraphs: [
                        "Preferences (appearance theme, byte-unit style, size/age thresholds, and scan exclusions) are stored locally in standard macOS UserDefaults.",
                        "Saved scan snapshots and your undo-capable cleanup action log are stored locally under ~/Library/Application Support/Reclaim/. You can delete saved snapshots or clear exclusions at any time."
                    ]
                )

                LegalSectionCard(
                    icon: "checkmark.shield.fill",
                    color: .green,
                    title: "3. Full Disk Access & Limited Mode",
                    paragraphs: [
                        "macOS restricts access to protected locations such as Mail, Safari, Messages, and Time Machine preferences unless you grant Full Disk Access in System Settings.",
                        "Granting Full Disk Access is completely optional. Without it, Reclaim operates in Limited Mode on your Home folder and transparently lists skipped directories as unreadable gaps."
                    ]
                )

                LegalSectionCard(
                    icon: "icloud.slash.fill",
                    color: .indigo,
                    title: "4. Cloud Placeholders & Personal Libraries",
                    paragraphs: [
                        "Reclaim inspects filesystem flags to identify iCloud Drive dataless placeholders without triggering file downloads.",
                        "Reclaim’s compiled-in Safety Guard blocks direct modification of Apple Photos, Music, TV, Mail mailbox, and Messages chat databases."
                    ]
                )

                LegalSectionCard(
                    icon: "doc.text.magnifyingglass",
                    color: .purple,
                    title: "5. Redacted Support Diagnostics",
                    paragraphs: [
                        "If you choose to export diagnostics for troubleshooting, Reclaim produces a JSON summary containing only aggregate counts, volume capacities, OS version, FDA status, and rule pack version.",
                        "All user file paths, folder names, and personal identifiers are omitted from redacted diagnostics exports."
                    ]
                )

                LegalSectionCard(
                    icon: "network.slash",
                    color: .secondary,
                    title: "6. Network Requests",
                    paragraphs: [
                        "Reclaim makes zero automatic or background network connections and sends zero telemetry or analytics.",
                        "Outbound HTTPS requests occur only when you explicitly click “Check for Updates” or “Fetch Rule Updates” in Settings, and never transmit file paths, scan trees, volume identifiers, or personal filenames."
                    ]
                )

                // Quick Actions
                HStack(spacing: 10) {
                    Button {
                        appState.exportRedactedDiagnostics()
                    } label: {
                        Label("Export Redacted Diagnostics…", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.reclaimPrimary)

                    Button {
                        appState.permissionsProvider.openFullDiskAccessSettings()
                    } label: {
                        Label("Privacy Settings", systemImage: "gear")
                    }
                    .buttonStyle(.reclaimSecondary)

                    Spacer()

                    if !embeddedInSettings {
                        HStack(spacing: 6) {
                            Button("About Reclaim") {
                                openWindow(id: "about")
                            }
                            .buttonStyle(.reclaimLink)
                            Text("•").foregroundStyle(.tertiary)
                            Button("Terms of Use") {
                                openWindow(id: "terms")
                            }
                            .buttonStyle(.reclaimLink)
                        }
                        .controlSize(.small)
                    } else {
                        Link("Read Online", destination: ReclaimAppMetadata.privacyURL)
                            .font(.caption)
                    }
                }
                .padding(.top, 4)

                if !embeddedInSettings {
                    HStack(spacing: 8) {
                        Button("What Reclaim Never Touches") {
                            appState.showSafetySheet = true
                        }
                        .buttonStyle(.reclaimLink)
                        Text("•").foregroundStyle(.tertiary)
                        Link("View Privacy Policy Online", destination: ReclaimAppMetadata.privacyURL)
                        Text("•").foregroundStyle(.tertiary)
                        Link(ReclaimAppMetadata.supportEmail, destination: ReclaimAppMetadata.supportEmailURL)
                    }
                    .font(.caption)
                    .controlSize(.small)
                }
            }
            .padding(embeddedInSettings ? 20 : 24)
        }
        .frame(
            width: embeddedInSettings ? nil : 660,
            height: embeddedInSettings ? nil : 580
        )
        .background(embeddedInSettings ? Color.clear : Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Terms of Use View

struct TermsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var embeddedInSettings: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heroBanner(
                    icon: "doc.text.fill",
                    tint: .orange,
                    title: "Terms of Use",
                    subtitle: "Last Updated December 16, 2026 • Reclaim for macOS • reclaim.sunnysahsi.com",
                    summary: "By using Reclaim, you agree to review cleanup selections before confirming deletion and to maintain regular backups for irreplaceable personal files."
                )

                LegalSectionCard(
                    icon: "laptopcomputer",
                    color: .blue,
                    title: "1. Permitted Use",
                    paragraphs: [
                        "Reclaim is free to build, run, and use on macOS computers that you own or administer.",
                        "Reclaim is designed strictly for disk usage visualization, storage analysis, and user-approved cleanup."
                    ]
                )

                LegalSectionCard(
                    icon: "basket.fill",
                    color: .green,
                    title: "2. User Review & Deletion Responsibility",
                    paragraphs: [
                        "Reclaim classifies recommendations into Safe, Review, and Advanced tiers, explains what will happen after removal, and defaults to moving items to Trash with an Undo receipt.",
                        "However, you remain responsible for verifying staged items in the Collector before confirming any action—particularly Review items, Duplicate file copies, and permanent actions (Delete Permanently or Empty Trash), which cannot be undone by Reclaim."
                    ]
                )

                LegalSectionCard(
                    icon: "hand.raised.fill",
                    color: .orange,
                    title: "3. Safety Guard & Filesystem Estimates",
                    paragraphs: [
                        "Reclaim enforces a compiled-in Safety Guard denylist protecting macOS system volumes, SIP-protected directories, active open files, and personal media/Mail databases.",
                        "Metrics such as APFS purgeable space, clone/sparse file sharing, and local Time Machine snapshots reflect estimates reported by macOS filesystem APIs and may vary as macOS manages storage dynamically."
                    ]
                )

                LegalSectionCard(
                    icon: "externaldrive.badge.timemachine",
                    color: .red,
                    title: "4. No Warranty & Limitation of Liability",
                    paragraphs: [
                        "Reclaim is provided “AS IS” without warranties of any kind, express or implied. To the maximum extent permitted by applicable law, the authors are not liable for data loss, business interruption, or incidental damages arising from permanent deletions or owner-CLI commands you choose to execute.",
                        "We strongly recommend maintaining an up-to-date Time Machine or external backup before performing permanent cleanup."
                    ]
                )

                LegalSectionCard(
                    icon: "hammer.fill",
                    color: .purple,
                    title: "5. Third-Party Developer Tools & Paths",
                    paragraphs: [
                        "Built-in cleanup rules may identify standard cache or build artifact locations belonging to third-party tools (such as Xcode, Homebrew, npm, Cargo, Gradle, or Docker). All third-party product names belong to their respective owners and do not imply endorsement."
                    ]
                )

                LegalSectionCard(
                    icon: "arrow.triangle.2.circlepath",
                    color: .secondary,
                    title: "6. Updates to These Terms",
                    paragraphs: [
                        "These terms may be updated alongside future Reclaim versions or rule-pack releases. Continued use of updated builds constitutes acceptance of the revised terms."
                    ]
                )

                HStack(spacing: 10) {
                    Button {
                        appState.showSafetySheet = true
                    } label: {
                        Label("Inspect What Reclaim Never Touches", systemImage: "lock.shield")
                    }
                    .buttonStyle(.reclaimPrimary)

                    Spacer()

                    if !embeddedInSettings {
                        HStack(spacing: 6) {
                            Button("About Reclaim") {
                                openWindow(id: "about")
                            }
                            .buttonStyle(.reclaimLink)
                            Text("•").foregroundStyle(.tertiary)
                            Button("Privacy Policy") {
                                openWindow(id: "privacy")
                            }
                            .buttonStyle(.reclaimLink)
                        }
                        .controlSize(.small)
                    } else {
                        Link("Read Online", destination: ReclaimAppMetadata.termsURL)
                            .font(.caption)
                    }
                }
                .padding(.top, 4)

                if !embeddedInSettings {
                    HStack(spacing: 10) {
                        Link("Safety Rules Online", destination: ReclaimAppMetadata.safetyURL)
                        Text("•").foregroundStyle(.tertiary)
                        Link("View Terms Online", destination: ReclaimAppMetadata.termsURL)
                        Text("•").foregroundStyle(.tertiary)
                        Link(ReclaimAppMetadata.supportEmail, destination: ReclaimAppMetadata.supportEmailURL)
                    }
                    .font(.caption)
                }
            }
            .padding(embeddedInSettings ? 20 : 24)
        }
        .frame(
            width: embeddedInSettings ? nil : 660,
            height: embeddedInSettings ? nil : 580
        )
        .background(embeddedInSettings ? Color.clear : Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Shared Legal UI Helpers

@MainActor
private func heroBanner(
    icon: String,
    tint: Color,
    title: String,
    subtitle: String,
    summary: String
) -> some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 14) {
            ReclaimAppIconView(size: 52)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                    Text(title)
                        .font(.title2.bold())
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }

        Text(summary)
            .font(.callout)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
    }
    .padding(16)
    .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    .overlay(
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(tint.opacity(0.25), lineWidth: 1)
    )
}

private struct LegalSectionCard: View {
    let icon: String
    let color: Color
    let title: String
    let paragraphs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .font(.subheadline)
                    .frame(width: 20)
                Text(title)
                    .font(.headline)
            }

            ForEach(paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }
}
