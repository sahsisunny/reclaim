import AppKit
import CleanupPlanner
import PlatformAbstraction
import RulesEngine
import ScannerCore
import SwiftUI

// MARK: - Bottom Collector Tray

struct CollectorTrayBar: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "basket.fill")
                .font(.title3)
                .foregroundStyle(appState.collectorItems.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.accentColor))

            if appState.collectorItems.isEmpty {
                Text(appState.l("Collector is empty"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(appState.collectorItems.count) item\(appState.collectorItems.count == 1 ? "" : "s") staged • \(appState.formatBytes(appState.collectorTotalBytes))")
                        .font(.callout.weight(.semibold).monospacedDigit())
                    riskSummaryLine
                }
            }

            Spacer()

            if let undoCandidate = appState.lastCleanupResult, undoCandidate.canUndo, appState.lastUndoResult == nil {
                Button(appState.l("Undo Last Trash")) {
                    Task {
                        let undoRes = await appState.collectorManager.undo(result: undoCandidate, trashProvider: appState.trashProvider)
                        appState.lastUndoResult = undoRes
                        await appState.syncCollectorState()
                        appState.showToast("Restored \(undoRes.restoredCount) item\(undoRes.restoredCount == 1 ? "" : "s") from Trash")
                    }
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }

            if !appState.collectorItems.isEmpty {
                Button(appState.l("Clear")) {
                    appState.clearCollector()
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
            }

            Button {
                appState.showReviewAndClean = true
            } label: {
                Label(appState.l("Review & Clean…"), systemImage: "checkmark.shield")
            }
            .buttonStyle(.reclaimPrimary)
            .disabled(appState.collectorItems.isEmpty && appState.lastCleanupResult == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private var riskSummaryLine: some View {
        let safeCount = appState.collectorItems.filter { $0.riskLevel == .safe }.count
        let reviewCount = appState.collectorItems.filter { $0.riskLevel == .review }.count
        let advCount = appState.collectorItems.filter { $0.riskLevel == .advanced }.count

        var parts: [String] = []
        if safeCount > 0 { parts.append("🟢 \(safeCount) \(appState.l("Safe"))") }
        if reviewCount > 0 { parts.append("🟡 \(reviewCount) \(appState.l("Review"))") }
        if advCount > 0 { parts.append("🔴 \(advCount) \(appState.l("Advanced"))") }

        return Text(parts.joined(separator: "  •  "))
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Review & Clean Sheet

struct ReviewAndCleanSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(SharedReclaimServices.self) private var shared
    @Environment(\.dismiss) private var dismiss

    @State private var selectedAction: CleanupActionType = .moveToTrash
    @State private var destinationDirectory: String = ""
    @State private var showDryRunPreview: Bool = true
    @State private var dryRunPlan: CleanupDryRunPlan?
    @State private var isComputingDryRun: Bool = false
    @State private var isExecuting: Bool = false
    @State private var retryingOutcomeIDs: Set<UUID> = []

    @State private var acknowledgeWarnings: Bool = false
    @State private var confirmPermanentDelete: Bool = false

    @State private var executionResult: CleanupExecutionResult?
    @State private var undoResult: UndoResult?

    var body: some View {
        VStack(spacing: 0) {
            sheetHeader
            Divider()

            if let result = executionResult {
                executionResultView(result)
            } else {
                stagingAndDryRunView
            }

            Divider()
            sheetFooter
        }
        .frame(width: 780, height: 620)
        .onAppear {
            if appState.collectorItems.isEmpty, let last = appState.lastCleanupResult {
                executionResult = last
                undoResult = appState.lastUndoResult
            } else if showDryRunPreview {
                refreshDryRun()
            }
        }
        .onChange(of: selectedAction) { _, _ in
            confirmPermanentDelete = false
            acknowledgeWarnings = false
            if showDryRunPreview {
                refreshDryRun()
            }
        }
        .onChange(of: destinationDirectory) { _, _ in
            if showDryRunPreview {
                refreshDryRun()
            }
        }
        .onChange(of: appState.collectorItems) { _, _ in
            if executionResult == nil && showDryRunPreview {
                refreshDryRun()
            }
        }
    }

    private var sheetHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: executionResult == nil ? "basket.fill" : "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(executionResult == nil ? Color.accentColor : Color.green)
            VStack(alignment: .leading, spacing: 2) {
                Text(executionResult == nil ? "Review & Clean" : "Cleanup Complete")
                    .font(.title3.bold())
                if executionResult == nil {
                    Text("\(appState.collectorItems.count) item\(appState.collectorItems.count == 1 ? "" : "s") • \(appState.formatBytes(appState.collectorTotalBytes)) total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let res = executionResult {
                    Text("Executed at \(res.executedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Close") { dismiss() }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
        }
        .padding(18)
    }

    // MARK: - Staging & Dry-Run Preview

    private var stagingAndDryRunView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Action Picker
                VStack(alignment: .leading, spacing: 10) {
                    Text("Cleanup Action")
                        .font(.headline)

                    Picker("Action", selection: $selectedAction) {
                        ForEach(CleanupActionType.allCases, id: \.self) { action in
                            Label(action.displayName, systemImage: action.systemImage).tag(action)
                        }
                    }
                    .pickerStyle(.segmented)

                    if selectedAction == .moveToFolder || selectedAction == .compressArchive {
                        HStack {
                            Text("Destination:")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Text(destinationDirectory.isEmpty ? "No folder chosen" : destinationDirectory)
                                .font(.system(.callout, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Choose Folder…") {
                                pickDestinationFolder()
                            }
                            .buttonStyle(.reclaimSecondary)
                            .controlSize(.small)
                        }
                        .padding(10)
                        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                    }

                    if selectedAction == .deletePermanently {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Permanent deletion bypasses Trash and cannot be undone by Reclaim.", systemImage: "exclamationmark.triangle.fill")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.red)
                            Toggle("I understand these files will be permanently deleted and cannot be restored from Trash.", isOn: $confirmPermanentDelete)
                                .toggleStyle(.checkbox)
                                .font(.callout)
                        }
                        .padding(12)
                        .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(14)
                .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))

                // Dry-Run Preview Section
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Toggle(appState.l("Dry-Run Safety Preview"), isOn: $showDryRunPreview)
                            .font(.headline)
                            .onChange(of: showDryRunPreview) { _, on in
                                if on { refreshDryRun() }
                            }
                        Spacer()
                        Button("Run Dry-Run Check") {
                            showDryRunPreview = true
                            refreshDryRun()
                        }
                        .buttonStyle(.reclaimSecondary)
                        .controlSize(.small)
                        .disabled(isComputingDryRun || appState.collectorItems.isEmpty)
                    }

                    if showDryRunPreview {
                        if isComputingDryRun {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Evaluating Safety Guard, open file handles, and Time Machine status…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else if let plan = dryRunPlan {
                            dryRunSummaryBox(plan)
                        }
                    }
                }
                .padding(14)
                .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))

                // Grouped Staged Items
                ForEach(RiskLevel.allCases, id: \.self) { level in
                    let group = appState.collectorItems.filter { $0.riskLevel == level }
                    if !group.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("\(level.displayName) (\(group.count))", systemImage: level.systemImage)
                                    .font(.headline)
                                    .foregroundStyle(ReclaimPalette.riskColor(level, mode: appState.colorPalette))
                                Spacer()
                                let groupBytes = group.reduce(UInt64(0)) { $0 &+ $1.allocatedSize }
                                Text(appState.formatBytes(groupBytes))
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }

                            ForEach(group) { item in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.callout.weight(.medium))
                                        Text(item.path)
                                            .font(.system(.caption2, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        if !item.reason.isEmpty {
                                            Text(item.reason)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(appState.formatBytes(item.allocatedSize))
                                        .font(.callout.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    Button {
                                        appState.removeFromCollector(id: item.id)
                                    } label: {
                                        Image(systemName: "xmark.circle")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.reclaimGhost)
                                    .controlSize(.small)
                                    .help("Remove from Collector")
                                }
                                .padding(10)
                                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary, lineWidth: 1))
                            }
                        }
                    }
                }
            }
            .padding(18)
        }
    }

    private func dryRunSummaryBox(_ plan: CleanupDryRunPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                Label("Ready: \(appState.formatBytes(plan.allowedBytes))", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.callout.weight(.semibold))

                if !plan.warningItems.isEmpty {
                    Label("\(plan.warningItems.count) Warning\(plan.warningItems.count == 1 ? "" : "s") (\(appState.formatBytes(plan.warningBytes)))", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.callout.weight(.semibold))
                }

                if !plan.blockedItems.isEmpty {
                    Label("\(plan.blockedItems.count) Blocked (\(appState.formatBytes(plan.blockedBytes)))", systemImage: "hand.raised.fill")
                        .foregroundStyle(.red)
                        .font(.callout.weight(.semibold))
                }
            }

            if plan.requiresTimeMachineWarning {
                HStack(spacing: 8) {
                    Image(systemName: "clock.badge.exclamationmark")
                        .foregroundStyle(.orange)
                    Text("No recent Time Machine backup detected (last 14 days). Consider using “Move to Trash” instead of permanent deletion.")
                        .font(.caption)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            }

            if !plan.blockedItems.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Blocked by Safety Guard (will be skipped):")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                    ForEach(plan.blockedItems) { blocked in
                        Text("• \(blocked.item.path): \(blocked.verdict.blockReason ?? "Protected")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            }

            if !plan.warningItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Items Requiring Warning Acknowledgement:")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    ForEach(plan.warningItems) { warned in
                        Text("• \(warned.item.name): \(warned.verdict.warningReasons.joined(separator: " "))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("Proceed with warned items", isOn: $acknowledgeWarnings)
                        .toggleStyle(.checkbox)
                        .font(.caption.weight(.medium))
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    // MARK: - Execution Results View

    private func executionResultView(_ result: CleanupExecutionResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("You freed \(appState.formatBytes(result.freedBytes))")
                            .font(.title.bold())
                            .foregroundStyle(.green)
                        Text("\(result.succeededCount) succeeded • \(result.failedCount) failed or skipped")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if result.canUndo && undoResult == nil {
                        Button {
                            performUndo(result: result)
                        } label: {
                            Label("Undo (Restore from Trash)", systemImage: "arrow.uturn.backward.circle.fill")
                        }
                        .buttonStyle(.reclaimPrimary(tint: .blue))
                    }
                }
                .padding(16)
                .background(.green.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))

                if let undoResult {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Restored \(undoResult.restoredCount) item\(undoResult.restoredCount == 1 ? "" : "s") (\(appState.formatBytes(undoResult.restoredBytes)))")
                                .font(.callout.weight(.semibold))
                            if !undoResult.errors.isEmpty {
                                Text(undoResult.errors.joined(separator: "\n"))
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                }

                HStack {
                    Text("Action Outcomes")
                        .font(.headline)
                    Spacer()
                    Menu("Export Action Log") {
                        Button("Export as CSV…") { appState.exportActionLogCSV() }
                        Button("Export as JSON…") { appState.exportActionLogJSON() }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                    ForEach(result.outcomes) { outcome in
                        HStack(spacing: 10) {
                            Image(systemName: outcome.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(outcome.succeeded ? .green : .red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(outcome.path)
                                    .font(.system(.caption, design: .monospaced))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                if let msg = outcome.errorMessage {
                                    Text(msg)
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                            Spacer()
                            if isPermissionDeniedRetryable(outcome) {
                                Button {
                                    retryWithAdminHelper(outcome: outcome, in: result)
                                } label: {
                                    if retryingOutcomeIDs.contains(outcome.id) {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Label("Retry with Admin Helper", systemImage: "lock.shield")
                                    }
                                }
                                .buttonStyle(.reclaimSecondary)
                                .controlSize(.small)
                                .disabled(retryingOutcomeIDs.contains(outcome.id))
                            }
                            Text(outcome.action.displayName)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(appState.formatBytes(outcome.allocatedSize))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                    }
            }
            .padding(18)
        }
    }

    // MARK: - Footer

    private var sheetFooter: some View {
        HStack {
            if executionResult == nil {
                Button("Clear Collector") {
                    appState.clearCollector()
                    dismiss()
                }
                .buttonStyle(.reclaimDestructive)
                .disabled(appState.collectorItems.isEmpty || isExecuting)

                Spacer()

                if selectedAction == .deletePermanently {
                    Button {
                        executeCleanup()
                    } label: {
                        if isExecuting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(executeButtonTitle)
                        }
                    }
                    .buttonStyle(.reclaimDestructive(prominent: true))
                    .disabled(!canExecute)
                } else {
                    Button {
                        executeCleanup()
                    } label: {
                        if isExecuting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(executeButtonTitle)
                        }
                    }
                    .buttonStyle(.reclaimPrimary)
                    .disabled(!canExecute)
                }
            } else {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.reclaimPrimary)
            }
        }
        .padding(16)
    }

    private var executeButtonTitle: String {
        switch selectedAction {
        case .moveToTrash: appState.l("Move to Trash")
        case .deletePermanently: appState.l("Delete Permanently")
        case .moveToFolder: "Move to Folder"
        case .compressArchive: "Compress & Archive"
        case .ignoreForever: "Ignore Selected Forever"
        }
    }

    private func isPermissionDeniedRetryable(_ outcome: CleanupItemOutcome) -> Bool {
        guard !outcome.succeeded else { return false }
        guard outcome.action == .moveToTrash || outcome.action == .deletePermanently else { return false }
        let msg = (outcome.errorMessage ?? "").lowercased()
        // Never allow retrying items blocked by SafetyGuard or skipped due to warnings.
        if msg.contains("blocked") || msg.contains("skipped") {
            return false
        }
        return msg.contains("permission") || msg.contains("denied") || msg.contains("permitted") || msg.contains("privileg") || msg.contains("access")
    }

    private func retryWithAdminHelper(outcome: CleanupItemOutcome, in currentResult: CleanupExecutionResult) {
        retryingOutcomeIDs.insert(outcome.id)
        Task {
            do {
                try await shared.privilegedHelperClient.deleteProtectedItem(at: outcome.path)
                await MainActor.run {
                    retryingOutcomeIDs.remove(outcome.id)
                    let updatedOutcomes = currentResult.outcomes.map { entry in
                        guard entry.id == outcome.id else { return entry }
                        return CleanupItemOutcome(
                            id: entry.id,
                            path: entry.path,
                            allocatedSize: entry.allocatedSize,
                            action: entry.action,
                            succeeded: true,
                            errorMessage: nil,
                            trashReceipt: nil
                        )
                    }
                    let newResult = CleanupExecutionResult(
                        id: currentResult.id,
                        executedAt: currentResult.executedAt,
                        freedBytes: currentResult.freedBytes &+ outcome.allocatedSize,
                        succeededCount: currentResult.succeededCount + 1,
                        failedCount: max(0, currentResult.failedCount - 1),
                        outcomes: updatedOutcomes,
                        canUndo: currentResult.canUndo
                    )
                    self.executionResult = newResult
                    self.appState.lastCleanupResult = newResult
                    self.appState.recomputeInsights()
                    self.appState.showToast("Removed protected item via Admin Helper")
                }
            } catch {
                await MainActor.run {
                    retryingOutcomeIDs.remove(outcome.id)
                    let updatedOutcomes = currentResult.outcomes.map { entry in
                        guard entry.id == outcome.id else { return entry }
                        return CleanupItemOutcome(
                            id: entry.id,
                            path: entry.path,
                            allocatedSize: entry.allocatedSize,
                            action: entry.action,
                            succeeded: false,
                            errorMessage: error.localizedDescription,
                            trashReceipt: entry.trashReceipt
                        )
                    }
                    let newResult = CleanupExecutionResult(
                        id: currentResult.id,
                        executedAt: currentResult.executedAt,
                        freedBytes: currentResult.freedBytes,
                        succeededCount: currentResult.succeededCount,
                        failedCount: currentResult.failedCount,
                        outcomes: updatedOutcomes,
                        canUndo: currentResult.canUndo
                    )
                    self.executionResult = newResult
                    self.appState.showToast(error.localizedDescription)
                }
            }
        }
    }

    private var canExecute: Bool {
        guard !appState.collectorItems.isEmpty, !isExecuting else { return false }
        if selectedAction == .deletePermanently && !confirmPermanentDelete {
            return false
        }
        if (selectedAction == .moveToFolder || selectedAction == .compressArchive) && destinationDirectory.isEmpty {
            return false
        }
        return true
    }

    // MARK: - Actions

    private func pickDestinationFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Destination"
        if panel.runModal() == .OK, let url = panel.url {
            destinationDirectory = url.path
        }
    }

    private func refreshDryRun() {
        let items = appState.collectorItems
        guard !items.isEmpty else {
            dryRunPlan = nil
            return
        }
        isComputingDryRun = true
        let action = selectedAction
        let dest = destinationDirectory.isEmpty ? nil : destinationDirectory

        Task {
            let plan = await appState.collectorManager.dryRun(
                items: items,
                action: action,
                destinationDir: dest,
                fileSystem: appState.fileSystem,
                volumeProvider: appState.volumeProvider
            )
            await MainActor.run {
                self.dryRunPlan = plan
                self.isComputingDryRun = false
            }
        }
    }

    private func executeCleanup() {
        isExecuting = true
        let items = appState.collectorItems
        let action = selectedAction
        let dest = destinationDirectory.isEmpty ? nil : destinationDirectory
        let allowWarn = acknowledgeWarnings

        Task {
            let plan: CleanupDryRunPlan
            if let existing = dryRunPlan {
                plan = existing
            } else {
                plan = await appState.collectorManager.dryRun(
                    items: items,
                    action: action,
                    destinationDir: dest,
                    fileSystem: appState.fileSystem,
                    volumeProvider: appState.volumeProvider
                )
            }

            let result = await appState.collectorManager.execute(
                plan: plan,
                destinationDir: dest,
                allowWarnings: allowWarn,
                fileSystem: appState.fileSystem,
                trashProvider: appState.trashProvider
            )

            await appState.syncCollectorState()
            await MainActor.run {
                self.executionResult = result
                self.appState.lastCleanupResult = result
                self.appState.lastUndoResult = nil
                self.isExecuting = false
                self.appState.recomputeInsights()
            }
        }
    }

    private func performUndo(result: CleanupExecutionResult) {
        Task {
            let res = await appState.collectorManager.undo(
                result: result,
                trashProvider: appState.trashProvider
            )
            await appState.syncCollectorState()
            await MainActor.run {
                self.undoResult = res
                self.appState.lastUndoResult = res
            }
        }
    }
}

// MARK: - App Uninstall & Leftovers Sheet

struct AppUninstallSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let appPath: String

    @State private var appSizeBytes: UInt64 = 0
    @State private var leftovers: [AppLeftoverCandidate] = []
    @State private var selectedPaths: Set<String> = []
    @State private var includeAppBundle: Bool = true
    @State private var isLoading: Bool = true

    private var appName: String {
        URL(fileURLWithPath: appPath).lastPathComponent
    }

    private var totalSelectedBytes: UInt64 {
        let appBytes = includeAppBundle ? appSizeBytes : 0
        let leftoverBytes = leftovers
            .filter { selectedPaths.contains($0.path) }
            .reduce(UInt64(0)) { $0 &+ $1.allocatedSize }
        return appBytes &+ leftoverBytes
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appPath))
                    .resizable()
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Uninstall \(appName)")
                        .font(.title3.bold())
                    Text(appPath)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            Divider()

            if isLoading {
                ProgressView("Checking ~/Library and /Library for associated leftovers…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle(isOn: $includeAppBundle) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Application Bundle: \(appName)")
                                        .font(.callout.weight(.semibold))
                                    Text(appPath)
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(appState.formatBytes(appSizeBytes))
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(12)
                        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))

                        HStack {
                            Text("Associated Library Leftovers (\(leftovers.count))")
                                .font(.headline)
                            Spacer()
                            if !leftovers.isEmpty {
                                Button("Select All") {
                                    selectedPaths = Set(leftovers.map(\.path))
                                }
                                .buttonStyle(.reclaimLink)
                                Button("Select None") {
                                    selectedPaths.removeAll()
                                }
                                .buttonStyle(.reclaimLink)
                            }
                        }
                        .controlSize(.small)

                        if leftovers.isEmpty {
                            Text("No matching Application Support, Cache, Container, or Preference leftovers were found for \(appName).")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                        } else {
                            ForEach(leftovers) { candidate in
                                Toggle(isOn: Binding(
                                    get: { selectedPaths.contains(candidate.path) },
                                    set: { isOn in
                                        if isOn {
                                            selectedPaths.insert(candidate.path)
                                        } else {
                                            selectedPaths.remove(candidate.path)
                                        }
                                    }
                                )) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(candidate.name)
                                                    .font(.callout.weight(.medium))
                                                Text(candidate.category)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 1)
                                                    .background(.quaternary, in: Capsule())
                                            }
                                            Text(candidate.path)
                                                .font(.system(.caption2, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        Text(appState.formatBytes(candidate.allocatedSize))
                                            .font(.callout.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .toggleStyle(.checkbox)
                                .padding(10)
                                .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .padding(18)
                }
            }

            Divider()

            HStack {
                Text("Selected: \(appState.formatBytes(totalSelectedBytes))")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Stage in Collector") {
                    stageSelected(openReview: false)
                }
                .buttonStyle(.reclaimSecondary)
                .disabled(!includeAppBundle && selectedPaths.isEmpty)

                Button("Review & Trash…") {
                    stageSelected(openReview: true)
                }
                .buttonStyle(.reclaimPrimary)
                .disabled(!includeAppBundle && selectedPaths.isEmpty)
            }
            .padding(16)
        }
        .frame(width: 620, height: 500)
        .task(id: appPath) {
            await loadAppAndLeftovers()
        }
    }

    private func loadAppAndLeftovers() async {
        isLoading = true
        let fs = appState.fileSystem
        let tree = appState.scanTree
        let target = appPath

        let result = await Task.detached(priority: .userInitiated) {
            let guardObj = SafetyGuard()
            let size: UInt64
            if let tree, let nid = tree.findNode(byPath: target), let node = tree.node(id: nid) {
                size = node.allocatedSize
            } else if let meta = try? fs.statItem(at: target) {
                size = meta.allocatedSize
            } else {
                size = 0
            }

            let found: [AppLeftoverCandidate]
            if let tree {
                let treeHits = guardObj.findAppLeftovers(forAppAt: target, in: tree, fileSystem: fs)
                if !treeHits.isEmpty {
                    found = treeHits
                } else {
                    found = guardObj.findAppLeftovers(forAppAt: target, fileSystem: fs)
                }
            } else {
                found = guardObj.findAppLeftovers(forAppAt: target, fileSystem: fs)
            }
            return (size, found)
        }.value

        self.appSizeBytes = result.0
        self.leftovers = result.1
        self.selectedPaths = Set(result.1.map(\.path))
        self.isLoading = false
    }

    private func stageSelected(openReview: Bool) {
        var batch: [(path: String, name: String, size: UInt64, nodeID: NodeID?, risk: RiskLevel, reason: String)] = []
        if includeAppBundle {
            batch.append((
                path: appPath,
                name: appName,
                size: appSizeBytes,
                nodeID: appState.scanTree?.findNode(byPath: appPath),
                risk: .review,
                reason: "Application bundle selected for uninstall"
            ))
        }
        for candidate in leftovers where selectedPaths.contains(candidate.path) {
            batch.append((
                path: candidate.path,
                name: candidate.name,
                size: candidate.allocatedSize,
                nodeID: candidate.nodeID,
                risk: .review,
                reason: "Associated \(candidate.category) leftover for \(appName)"
            ))
        }

        Task {
            let collectorItems = batch.map { entry in
                CollectorItem(
                    nodeID: entry.nodeID,
                    path: entry.path,
                    name: entry.name,
                    allocatedSize: entry.size,
                    riskLevel: entry.risk,
                    reason: entry.reason,
                    ownerApp: appName,
                    isExplicitSelection: true
                )
            }
            await appState.collectorManager.add(contentsOf: collectorItems)
            await appState.syncCollectorState()
            await MainActor.run {
                dismiss()
                if openReview {
                    appState.showReviewAndClean = true
                }
            }
        }
    }
}
