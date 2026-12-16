import AppKit
import RulesEngine
import ScannerCore
import SwiftUI

struct SmartReviewView: View {
    @Environment(AppState.self) private var appState
    @State private var selectedRiskFilter: RiskLevel?
    @State private var expandedRuleIDs: Set<String> = []
    @State private var checkedItemsByRule: [String: Set<NodeID>] = [:]
    @State private var copiedCommandRuleID: String?

    private var evaluation: RuleEvaluationResult? {
        appState.ruleEvaluation
    }

    private var filteredSuggestions: [CleanupSuggestion] {
        guard let suggestions = evaluation?.suggestions else { return [] }
        guard let selectedRiskFilter else { return suggestions }
        return suggestions.filter { $0.rule.riskLevel == selectedRiskFilter }
    }

    var body: some View {
        VStack(spacing: 0) {
            if appState.scanTree == nil {
                ContentUnavailableView(
                    "Scan a Volume First",
                    systemImage: "sparkles",
                    description: Text("Run a disk scan to see ranked, plain-language cleanup recommendations.")
                )
            } else if let evaluation {
                headerBar(evaluation: evaluation)
                Divider()

                if filteredSuggestions.isEmpty {
                    ContentUnavailableView(
                        "No Suggestions in This Filter",
                        systemImage: "checkmark.circle",
                        description: Text("Everything matching this risk tier is already clean or ignored.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(filteredSuggestions) { suggestion in
                                suggestionCard(suggestion)
                            }
                        }
                        .padding(20)
                    }
                }
            } else {
                ProgressView("Analyzing scan results…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            seedSelectionsIfNeeded()
        }
        .onChange(of: appState.ruleEvaluation?.suggestions.count ?? 0) { _, _ in
            seedSelectionsIfNeeded()
        }
    }

    private func headerBar(evaluation: RuleEvaluationResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(appState.l("Smart Review"))
                        .font(.title2.bold())
                    Text("You can safely free \(appState.formatBytes(evaluation.totalSafeReclaimableBytes)) right now (\(appState.formatBytes(evaluation.totalAllReclaimableBytes)) total across all tiers).")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    appState.addAllSafeSuggestions()
                } label: {
                    Label(appState.l("Add All Safe Suggestions"), systemImage: "plus.circle.fill")
                }
                .buttonStyle(.reclaimPrimary)
                .disabled(evaluation.totalSafeReclaimableBytes == 0)
            }

            HStack(spacing: 8) {
                filterPill(title: "All (\(evaluation.suggestions.count))", risk: nil)
                ForEach(RiskLevel.allCases, id: \.self) { level in
                    let count = evaluation.suggestions.filter { $0.rule.riskLevel == level }.count
                    filterPill(title: "\(level.badgeSymbol) \(appState.localizedRiskName(level)) (\(count))", risk: level)
                }
                Spacer()
            }
        }
        .padding(18)
        .background(.bar)
    }

    @ViewBuilder
    private func filterPill(title: String, risk: RiskLevel?) -> some View {
        let active = selectedRiskFilter == risk
        if active {
            Button(title) {
                selectedRiskFilter = risk
            }
            .buttonStyle(.reclaimPrimary(tint: risk.map { ReclaimPalette.riskColor($0, mode: appState.colorPalette) } ?? .accentColor))
            .controlSize(.small)
        } else {
            Button(title) {
                selectedRiskFilter = risk
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)
        }
    }

    private func suggestionCard(_ suggestion: CleanupSuggestion) -> some View {
        let rule = suggestion.rule
        let isExpanded = expandedRuleIDs.contains(suggestion.id)
        let checked = checkedSet(for: suggestion)
        let selectedBytes = suggestion.items
            .filter { checked.contains($0.nodeID) }
            .reduce(UInt64(0)) { $0 &+ $1.allocatedSize }

        return VStack(alignment: .leading, spacing: 12) {
            // Card top row
            HStack(alignment: .top, spacing: 12) {
                Text(rule.riskLevel.badgeSymbol)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(rule.title)
                            .font(.headline)
                        Text(appState.localizedRiskName(rule.riskLevel))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ReclaimPalette.riskColor(rule.riskLevel, mode: appState.colorPalette))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(ReclaimPalette.riskColor(rule.riskLevel, mode: appState.colorPalette).opacity(0.14), in: Capsule())
                        Text(rule.category)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(suggestion.items.count) item\(suggestion.items.count == 1 ? "" : "s") • \(appState.formatBytes(suggestion.totalReclaimableBytes)) reclaimable")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    if isExpanded {
                        expandedRuleIDs.remove(suggestion.id)
                    } else {
                        expandedRuleIDs.insert(suggestion.id)
                    }
                } label: {
                    Label(isExpanded ? "Hide Items" : "Show Items", systemImage: isExpanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }

            // Plain-language explanations
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Text(appState.l("What is this?"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(rule.explanation)
                        .font(.callout)
                }
                GridRow {
                    Text(appState.l("What happens next?"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(rule.regenerationInfo)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            // Owner-aware CLI command if available
            if let cli = resolvedOwnerCommand(for: rule) {
                HStack(spacing: 10) {
                    Image(systemName: "terminal")
                        .foregroundStyle(.secondary)
                    Text(cli)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(cli, forType: .string)
                        copiedCommandRuleID = suggestion.id
                    } label: {
                        Label(copiedCommandRuleID == suggestion.id ? "Copied" : "Copy Command", systemImage: copiedCommandRuleID == suggestion.id ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.reclaimSecondary)
                    .controlSize(.small)
                }
                .padding(10)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
            }

            // Expandable items list
            if isExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Button("Select All") {
                            checkedItemsByRule[suggestion.id] = Set(suggestion.items.map(\.nodeID))
                        }
                        .buttonStyle(.reclaimLink)

                        Button("Select None") {
                            checkedItemsByRule[suggestion.id] = []
                        }
                        .buttonStyle(.reclaimLink)

                        Spacer()
                    }
                    .controlSize(.small)

                    Divider()

                    ForEach(suggestion.items.prefix(100)) { item in
                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(
                                get: { checked.contains(item.nodeID) },
                                set: { isOn in
                                    var updated = checkedSet(for: suggestion)
                                    if isOn {
                                        updated.insert(item.nodeID)
                                    } else {
                                        updated.remove(item.nodeID)
                                    }
                                    checkedItemsByRule[suggestion.id] = updated
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(item.path)
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    if let note = item.note {
                                        Text("• \(note)")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                    }
                                }
                            }

                            Spacer()

                            Text(appState.formatBytes(item.allocatedSize))
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)

                            Button {
                                appState.jumpToNodeInExplorer(item.nodeID)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .buttonStyle(.reclaimGhost)
                            .controlSize(.small)
                            .help("Show in Explorer")

                            Button {
                                appState.permissionsProvider.revealInFileBrowser(path: item.path)
                            } label: {
                                Image(systemName: "folder")
                            }
                            .buttonStyle(.reclaimGhost)
                            .controlSize(.small)
                            .help("Reveal in Finder")
                        }
                        .padding(.vertical, 2)
                    }

                    if suggestion.items.count > 100 {
                        Text("Showing top 100 of \(suggestion.items.count) items by size.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary, lineWidth: 1))
            }

            // Action Footer
            HStack {
                if suggestion.canDeleteDirectly {
                    Button {
                        appState.addSuggestionToCollector(suggestion, itemIDs: checked)
                    } label: {
                        Label(appState.l("Add Selected to Collector") + " (\(appState.formatBytes(selectedBytes)))", systemImage: "basket.fill")
                    }
                    .buttonStyle(.reclaimPrimary(tint: rule.riskLevel == .safe ? .green : .accentColor))
                    .disabled(checked.isEmpty)
                } else {
                    switch rule.recommendedAction {
                    case .revealAndOpenApp:
                        if let firstPath = suggestion.items.first?.path {
                            Button("Reveal in Finder") {
                                appState.permissionsProvider.revealInFileBrowser(path: firstPath)
                            }
                            .buttonStyle(.reclaimSecondary)
                        }
                        Text("Protected library — manage inside \(rule.ownerAppHint ?? "the owning app").")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .moveOrArchive:
                        Button {
                            appState.addSuggestionToCollector(suggestion, itemIDs: checked)
                        } label: {
                            Label("Stage for Move / Archive (\(appState.formatBytes(selectedBytes)))", systemImage: "archivebox")
                        }
                        .buttonStyle(.reclaimSecondary)
                        .disabled(checked.isEmpty)
                    case .ownerCommand:
                        Text("Use the official command above for safest cleanup.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let firstPath = suggestion.items.first?.path {
                            Button("Reveal Folder") {
                                appState.permissionsProvider.revealInFileBrowser(path: firstPath)
                            }
                            .buttonStyle(.reclaimSecondary)
                            .controlSize(.small)
                        }
                    default:
                        EmptyView()
                    }
                }
                Spacer()
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }

    private func resolvedOwnerCommand(for rule: CleanupRule) -> String? {
        if let cmd = rule.ownerCommand, !cmd.isEmpty {
            return cmd
        }
        if case .ownerCommand(let cmd) = rule.recommendedAction {
            return cmd
        }
        return nil
    }

    private func checkedSet(for suggestion: CleanupSuggestion) -> Set<NodeID> {
        if let existing = checkedItemsByRule[suggestion.id] {
            return existing
        }
        return Set(suggestion.items.map(\.nodeID))
    }

    private func seedSelectionsIfNeeded() {
        guard let suggestions = evaluation?.suggestions else { return }
        for suggestion in suggestions where checkedItemsByRule[suggestion.id] == nil {
            checkedItemsByRule[suggestion.id] = Set(suggestion.items.map(\.nodeID))
        }
    }
}
