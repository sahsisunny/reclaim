import AppKit
import Foundation
import SwiftUI

enum ReclaimAppMetadata {
    static let appName = "Reclaim"
    static let tagline = "See every byte, understand it, and clean it safely, with an undo."
    static let websiteURL = URL(string: "https://reclaim.sunnysahsi.com")!
    static let aboutURL = URL(string: "https://reclaim.sunnysahsi.com/about")!
    static let privacyURL = URL(string: "https://reclaim.sunnysahsi.com/privacy")!
    static let termsURL = URL(string: "https://reclaim.sunnysahsi.com/terms")!
    static let safetyURL = URL(string: "https://reclaim.sunnysahsi.com/safety")!
    static let supportEmail = "sahsisunny@gmail.com"
    static let supportEmailURL = URL(string: "mailto:sahsisunny@gmail.com")!
    static let developerName = "Sunny Sahsi"
    static let developerRole = "Full Stack & Systems Engineer"
    static let developerWebsiteURL = URL(string: "https://sunnysahsi.com")!
    static let developerGitHubURL = URL(string: "https://github.com/sahsisunny")!
    static let developerLinkedInURL = URL(string: "https://www.linkedin.com/in/sahsisunny/")!
    static let developerTwitterURL = URL(string: "https://twitter.com/sahsisunny")!
    static let copyrightNotice = "© 2026 Sunny Sahsi • reclaim.sunnysahsi.com"

    static var marketingVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return (version?.isEmpty == false ? version : nil) ?? "0.1.0"
    }

    static var buildNumber: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        return (build?.isEmpty == false ? build : nil) ?? "1"
    }

    static var architectureLabel: String {
        #if arch(arm64)
        "Apple Silicon (arm64)"
        #elseif arch(x86_64)
        "Intel (x86_64)"
        #else
        "Native"
        #endif
    }

    static var macOSVersionLabel: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
}

struct AboutView: View {
    @Environment(AppState.self) private var appState

    var embeddedInSettings: Bool = false

    var body: some View {
        ReclaimPageScrollView {
            heroHeader
            pillarsRow
            systemDetailsCard
            architectureCard
            developerCard
            linksAndActionsSection

            Text(ReclaimAppMetadata.copyrightNotice)
                .font(ReclaimTypography.secondary)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)
                .padding(.bottom, 6)
        }
    }

    private var heroHeader: some View {
        VStack(spacing: 10) {
            ReclaimAppIconView(size: embeddedInSettings ? 84 : 96)

            Text(ReclaimAppMetadata.appName)
                .font(ReclaimTypography.pageTitle)

            Text(ReclaimAppMetadata.tagline)
                .font(ReclaimTypography.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            HStack(spacing: 8) {
                Label("Version \(ReclaimAppMetadata.marketingVersion) (\(ReclaimAppMetadata.buildNumber))", systemImage: "tag.fill")
                Text("•")
                    .foregroundStyle(.tertiary)
                Label(ReclaimAppMetadata.architectureLabel, systemImage: "cpu")
                Text("•")
                    .foregroundStyle(.tertiary)
                Link("reclaim.sunnysahsi.com", destination: ReclaimAppMetadata.websiteURL)
            }
            .font(ReclaimTypography.secondary.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.quaternary.opacity(0.45), in: Capsule())
        }
        .frame(maxWidth: .infinity)
    }

    private var pillarsRow: some View {
        LazyVGrid(
            columns: [GridItem(.flexible()), GridItem(.flexible())],
            spacing: 8
        ) {
            pillarBadge(icon: "lock.shield.fill", color: .blue, title: "100% Local Processing")
            pillarBadge(icon: "eye.slash.fill", color: .indigo, title: "Zero Telemetry")
            pillarBadge(icon: "arrow.uturn.backward.circle.fill", color: .green, title: "Trash-First with Undo")
            pillarBadge(icon: "checkmark.shield.fill", color: .orange, title: "Safety Guard Enforced")
        }
    }

    private var systemDetailsCard: some View {
        ReclaimSectionCard(
            icon: "info.circle.fill",
            tint: .accentColor,
            title: "Environment & Engine",
            subtitle: "macOS runtime, rule catalog, and volume inspection status."
        ) {
            Button {
                copySystemSummary()
            } label: {
                Label("Copy Info", systemImage: "doc.on.doc")
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                detailRow(icon: "desktopcomputer", label: "Operating System", value: ReclaimAppMetadata.macOSVersionLabel)
                detailRow(icon: "checklist", label: "Cleanup Rule Pack", value: "v\(appState.rulePack.version) (\(appState.rulePack.rules.count) rules)")
                detailRow(
                    icon: appState.fdaStatus == .granted ? "checkmark.shield.fill" : "exclamationmark.shield",
                    label: "Full Disk Access",
                    value: appState.fdaStatus == .granted ? "Granted" : "Limited Mode"
                )
                detailRow(icon: "internaldrive", label: "Mounted Volumes", value: "\(appState.volumes.count)")
            }
        }
    }

    private var architectureCard: some View {
        ReclaimSectionCard(
            icon: "shippingbox.fill",
            tint: .purple,
            title: "Built with Modular Swift 6 Architecture",
            subtitle: "Strictly typed packages separating APFS scanning, rules, and cleanup safety."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                moduleRow(icon: "magnifyingglass.circle.fill", color: .blue, name: "ScannerCore", summary: "Parallel bulk-attribute traversal, APFS firmlink & cloud placeholder accounting.")
                moduleRow(icon: "sparkles", color: .green, name: "RulesEngine", summary: "Declarative JSON cleanup rules with risk tiers and regeneration notes.")
                moduleRow(icon: "shield.lefthalf.filled", color: .orange, name: "CleanupPlanner", summary: "Dry-run preview, SafetyGuard denylists, Trash receipts, and Undo.")
                moduleRow(icon: "doc.text.magnifyingglass", color: .purple, name: "Snapshots", summary: "Active scan CSV and JSON report exporter.")
            }
        }
    }

    private var developerCard: some View {
        ReclaimSectionCard(
            icon: "person.crop.circle.fill",
            tint: .blue,
            title: "Developer & Contact",
            subtitle: "\(ReclaimAppMetadata.developerName) • \(ReclaimAppMetadata.developerRole)"
        ) {
            Link("sunnysahsi.com", destination: ReclaimAppMetadata.developerWebsiteURL)
                .font(ReclaimTypography.secondary.weight(.medium))
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                detailRow(icon: "person.text.rectangle", label: "Developer", value: "\(ReclaimAppMetadata.developerName) (\(ReclaimAppMetadata.developerRole))")
                HStack(spacing: 8) {
                    Image(systemName: "envelope.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                        .font(ReclaimTypography.secondary)
                    Text("Email")
                        .font(ReclaimTypography.body)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Link(ReclaimAppMetadata.supportEmail, destination: ReclaimAppMetadata.supportEmailURL)
                        .font(ReclaimTypography.secondaryMono.weight(.medium))
                }

                HStack(spacing: 12) {
                    Link("Portfolio", destination: ReclaimAppMetadata.developerWebsiteURL)
                    Text("•").foregroundStyle(.tertiary)
                    Link("GitHub", destination: ReclaimAppMetadata.developerGitHubURL)
                    Text("•").foregroundStyle(.tertiary)
                    Link("LinkedIn", destination: ReclaimAppMetadata.developerLinkedInURL)
                    Text("•").foregroundStyle(.tertiary)
                    Link("X", destination: ReclaimAppMetadata.developerTwitterURL)
                }
                .font(ReclaimTypography.body)
                .padding(.top, 2)
            }
        }
    }

    private var linksAndActionsSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.open(ReclaimAppMetadata.privacyURL)
                } label: {
                    Label("Privacy Policy", systemImage: "hand.raised.fill")
                }
                .buttonStyle(.reclaimTile(tint: .green))
                .help(ReclaimAppMetadata.privacyURL.absoluteString)

                Button {
                    NSWorkspace.shared.open(ReclaimAppMetadata.termsURL)
                } label: {
                    Label("Terms of Use", systemImage: "doc.text.fill")
                }
                .buttonStyle(.reclaimTile(tint: .orange))
                .help(ReclaimAppMetadata.termsURL.absoluteString)
            }

            HStack(spacing: 8) {
                Button {
                    appState.openInPage(.safety)
                } label: {
                    Label("What Reclaim Never Touches", systemImage: "lock.shield")
                }
                .buttonStyle(.reclaimTile(tint: .blue))

                Button {
                    appState.openInPage(.permissions)
                } label: {
                    Label("Permissions & Setup Guide", systemImage: "checklist")
                }
                .buttonStyle(.reclaimTile(tint: .indigo))
            }

            HStack(spacing: 12) {
                Link("About Page", destination: ReclaimAppMetadata.aboutURL)
                Text("•").foregroundStyle(.tertiary)
                Link("Safety Rules", destination: ReclaimAppMetadata.safetyURL)
            }
            .font(ReclaimTypography.secondary)
            .padding(.top, 2)
        }
    }

    private func pillarBadge(icon: String, color: Color, title: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(ReclaimTypography.body)
            Text(title)
                .font(ReclaimTypography.bodyMedium)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private func detailRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .font(ReclaimTypography.secondary)
            Text(label)
                .font(ReclaimTypography.body)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(ReclaimTypography.bodyNumeric.weight(.medium))
        }
    }

    private func moduleRow(icon: String, color: Color, name: String, summary: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(ReclaimTypography.body)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(ReclaimTypography.bodyStrong)
                Text(summary)
                    .font(ReclaimTypography.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func copySystemSummary() {
        let summary = """
        \(ReclaimAppMetadata.appName) \(ReclaimAppMetadata.marketingVersion) (Build \(ReclaimAppMetadata.buildNumber))
        Website: \(ReclaimAppMetadata.websiteURL.absoluteString)
        OS: \(ReclaimAppMetadata.macOSVersionLabel) (\(ReclaimAppMetadata.architectureLabel))
        Rule Pack: v\(appState.rulePack.version) (\(appState.rulePack.rules.count) rules)
        Full Disk Access: \(appState.fdaStatus.rawValue)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(summary, forType: .string)
        appState.showToast("Copied Reclaim version and system info")
    }
}
