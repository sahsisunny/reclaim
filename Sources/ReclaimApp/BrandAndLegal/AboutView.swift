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
    @Environment(\.openWindow) private var openWindow

    var embeddedInSettings: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                heroHeader
                pillarsRow
                systemDetailsCard
                architectureCard
                developerCard
                linksAndActionsSection

                Text(ReclaimAppMetadata.copyrightNotice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
            }
            .padding(embeddedInSettings ? 20 : 24)
        }
        .frame(
            width: embeddedInSettings ? nil : 540,
            height: embeddedInSettings ? nil : 660
        )
        .background(embeddedInSettings ? Color.clear : Color(nsColor: .windowBackgroundColor))
    }

    private var heroHeader: some View {
        VStack(spacing: 10) {
            ReclaimAppIconView(size: embeddedInSettings ? 84 : 96)

            Text(ReclaimAppMetadata.appName)
                .font(.largeTitle.bold())

            Text(ReclaimAppMetadata.tagline)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)

            HStack(spacing: 8) {
                Label("Version \(ReclaimAppMetadata.marketingVersion) (\(ReclaimAppMetadata.buildNumber))", systemImage: "tag.fill")
                Text("•")
                    .foregroundStyle(.tertiary)
                Label(ReclaimAppMetadata.architectureLabel, systemImage: "cpu")
                Text("•")
                    .foregroundStyle(.tertiary)
                Link("reclaim.sunnysahsi.com", destination: ReclaimAppMetadata.websiteURL)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.quaternary.opacity(0.45), in: Capsule())
        }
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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Environment & Engine", systemImage: "info.circle.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    copySystemSummary()
                } label: {
                    Label("Copy Info", systemImage: "doc.on.doc")
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }

            Divider()

            detailRow(icon: "desktopcomputer", label: "Operating System", value: ReclaimAppMetadata.macOSVersionLabel)
            detailRow(icon: "checklist", label: "Cleanup Rule Pack", value: "v\(appState.rulePack.version) (\(appState.rulePack.rules.count) rules)")
            detailRow(
                icon: appState.fdaStatus == .granted ? "checkmark.shield.fill" : "exclamationmark.shield",
                label: "Full Disk Access",
                value: appState.fdaStatus == .granted ? "Granted" : "Limited Mode"
            )
            detailRow(icon: "internaldrive", label: "Mounted Volumes", value: "\(appState.volumes.count)")
        }
        .padding(14)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }

    private var architectureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Built with Modular Swift 6 Architecture", systemImage: "shippingbox.fill")
                .font(.subheadline.weight(.semibold))

            Divider()

            moduleRow(icon: "magnifyingglass.circle.fill", color: .blue, name: "ScannerCore", summary: "Parallel bulk-attribute traversal, APFS firmlink & cloud placeholder accounting.")
            moduleRow(icon: "sparkles", color: .green, name: "RulesEngine", summary: "Declarative JSON cleanup rules with risk tiers and regeneration notes.")
            moduleRow(icon: "shield.lefthalf.filled", color: .orange, name: "CleanupPlanner", summary: "Dry-run preview, SafetyGuard denylists, Trash receipts, and Undo.")
            moduleRow(icon: "clock.arrow.circlepath", color: .purple, name: "Snapshots", summary: "Local scan history, 30-day timeline tracking, and CSV/JSON exports.")
        }
        .padding(14)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }

    private var developerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Developer & Contact", systemImage: "person.crop.circle.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Link("sunnysahsi.com", destination: ReclaimAppMetadata.developerWebsiteURL)
                    .font(.caption.weight(.medium))
            }

            Divider()

            detailRow(icon: "person.text.rectangle", label: "Developer", value: "\(ReclaimAppMetadata.developerName) (\(ReclaimAppMetadata.developerRole))")
            HStack(spacing: 8) {
                Image(systemName: "envelope.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                    .font(.caption)
                Text("Email")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Link(ReclaimAppMetadata.supportEmail, destination: ReclaimAppMetadata.supportEmailURL)
                    .font(.caption.weight(.medium).monospaced())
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
            .font(.caption)
            .padding(.top, 2)
        }
        .padding(14)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }

    private var linksAndActionsSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    openWindow(id: "privacy")
                } label: {
                    Label("Privacy Policy", systemImage: "hand.raised.fill")
                }
                .buttonStyle(.reclaimTile(tint: .green))

                Button {
                    openWindow(id: "terms")
                } label: {
                    Label("Terms of Use", systemImage: "doc.text.fill")
                }
                .buttonStyle(.reclaimTile(tint: .orange))
            }

            HStack(spacing: 8) {
                Button {
                    appState.showSafetySheet = true
                } label: {
                    Label("What Reclaim Never Touches", systemImage: "lock.shield")
                }
                .buttonStyle(.reclaimTile(tint: .blue))

                Button {
                    appState.showOnboarding = true
                } label: {
                    Label("Permissions & Setup Guide", systemImage: "checklist")
                }
                .buttonStyle(.reclaimTile(tint: .indigo))
            }

            HStack(spacing: 12) {
                Link("About Page", destination: ReclaimAppMetadata.aboutURL)
                Text("•").foregroundStyle(.tertiary)
                Link("Safety Rules", destination: ReclaimAppMetadata.safetyURL)
                Text("•").foregroundStyle(.tertiary)
                Link("Privacy Online", destination: ReclaimAppMetadata.privacyURL)
                Text("•").foregroundStyle(.tertiary)
                Link("Terms Online", destination: ReclaimAppMetadata.termsURL)
            }
            .font(.caption)
            .padding(.top, 2)
        }
    }

    private func pillarBadge(icon: String, color: Color, title: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.caption)
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private func detailRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .font(.caption)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.medium).monospacedDigit())
        }
    }

    private func moduleRow(icon: String, color: Color, name: String, summary: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.callout)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.caption.weight(.semibold))
                Text(summary)
                    .font(.caption2)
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
