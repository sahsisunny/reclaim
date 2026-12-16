import PlatformAbstraction
import ScannerCore
import SwiftUI

struct ExplorerWorkspaceView: View {
    @Environment(AppState.self) private var appState
    @FocusState private var isSearchFocused: Bool
    @State private var showFilterBar: Bool = false

    private var effectiveTree: ScanTree? {
        appState.activeTree
    }

    var body: some View {
        VStack(spacing: 0) {
            if appState.isScanning {
                liveProgressBanner
                Divider()
            } else if let error = appState.scanError {
                scanErrorBanner(error)
                Divider()
            }

            if let tree = effectiveTree, appState.currentNodeID != invalidNodeID {
                navigationAndToolbarBar(tree: tree)
                Divider()

                if showFilterBar || appState.isSearchOrDeepFilterActive {
                    filterBar
                    Divider()
                }

                if !tree.unreadableAreas.isEmpty {
                    unreadableNoticeStrip(count: tree.unreadableAreas.count)
                    Divider()
                }

                if appState.pendingChangedPathsCount > 0 && !appState.isScanning {
                    pendingChangesBanner
                    Divider()
                }

                activeVisualization(tree: tree)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.isScanning {
                scanningPlaceholder
            } else {
                HomeVolumePickerView(volume: appState.selectedVolumeInfo)
            }
        }
        .onChange(of: appState.searchFocusTrigger) { _, _ in
            isSearchFocused = true
        }
    }

    // MARK: - Live Progress & Error

    private var liveProgressBanner: some View {
        let progress = appState.scanProgress
        return HStack(spacing: 12) {
            if appState.isPaused {
                Image(systemName: "pause.circle.fill")
                    .foregroundStyle(.orange)
                    .font(.title3)
            } else {
                ProgressView()
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(appState.isPaused ? "Scan Paused" : "Scanning Disk…")
                        .font(.subheadline.weight(.semibold))
                    if let progress {
                        Text("\(progress.scannedFiles.formatted()) files • \(progress.scannedDirectories.formatted()) folders • \(appState.formatBytes(progress.totalAllocatedBytes))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                if let path = progress?.currentPath {
                    Text(path)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            Button(appState.isPaused ? "Resume" : "Pause") {
                appState.togglePause()
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)

            Button("Cancel", role: .destructive) {
                appState.cancelScan()
            }
            .buttonStyle(.reclaimDestructive)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.blue.opacity(0.08))
    }

    private func scanErrorBanner(_ error: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(error)
                .font(.callout)
            Spacer()
            Button("Retry") {
                appState.rescanCurrentRoot()
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.red.opacity(0.1))
    }

    private var scanningPlaceholder: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            Text("Building Disk Map…")
                .font(.title3.weight(.semibold))
            if let progress = appState.scanProgress {
                Text("\(progress.scannedFiles.formatted()) files • \(appState.formatBytes(progress.totalAllocatedBytes))")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Navigation & View Switcher

    private func navigationAndToolbarBar(tree: ScanTree) -> some View {
        @Bindable var bindableState = appState
        return HStack(spacing: 10) {
            HStack(spacing: 4) {
                Button {
                    appState.navigateBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
                .disabled(!appState.canNavigateBack)
                .help("Back (⌘[)")

                Button {
                    appState.navigateForward()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
                .disabled(!appState.canNavigateForward)
                .help("Forward (⌘])")

                Button {
                    appState.navigateUp()
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.reclaimSecondary)
                .controlSize(.small)
                .disabled(!appState.canNavigateUp)
                .help("Enclosing Folder (⌘↑)")
            }

            // Breadcrumbs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(appState.breadcrumbs.enumerated()), id: \.element.id) { index, crumb in
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Button {
                            appState.drillInto(crumb.id)
                        } label: {
                            Text(crumb.name)
                                .font(.callout.weight(crumb.id == appState.currentNodeID ? .semibold : .regular))
                                .foregroundStyle(crumb.id == appState.currentNodeID ? .primary : .secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    crumb.id == appState.currentNodeID ? Color.accentColor.opacity(0.12) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Search box
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("Filter or search…", text: $bindableState.searchText)
                    .textFieldStyle(.plain)
                    .font(.callout)
                    .focused($isSearchFocused)
                if !appState.searchText.isEmpty {
                    Button {
                        appState.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: 190)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 7))

            Button {
                showFilterBar.toggle()
            } label: {
                Image(systemName: appState.isSearchOrDeepFilterActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .buttonStyle(.reclaimSecondary)
            .controlSize(.small)
            .help("Toggle Filter Bar")

            if appState.viewMode == .treemap {
                Picker("Color", selection: $bindableState.treemapColorMode) {
                    ForEach(TreemapColorMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 112)
                .controlSize(.small)
            }

            Picker("View", selection: $bindableState.viewMode) {
                ForEach(ViewMode.allCases) { mode in
                    Label(mode.displayName, systemImage: mode.systemImage)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 150)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        @Bindable var bindableState = appState
        return HStack(spacing: 12) {
            Menu {
                Button("Any Size") { appState.filter.minSize = nil }
                Divider()
                Button("≥ 10 MB") { appState.filter.minSize = 10_000_000 }
                Button("≥ 100 MB") { appState.filter.minSize = 100_000_000 }
                Button("≥ 500 MB") { appState.filter.minSize = 500_000_000 }
                Button("≥ 1 GB") { appState.filter.minSize = 1_000_000_000 }
            } label: {
                Label(minSizeLabel, systemImage: "scalemass")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)

            Menu {
                Button("All Types") { appState.filter.kinds = nil }
                Divider()
                ForEach(FileKind.allCases, id: \.self) { kind in
                    Button {
                        toggleKindFilter(kind)
                    } label: {
                        HStack {
                            Label(kind.displayName, systemImage: kind.systemImage)
                            if appState.filter.kinds?.contains(kind) == true {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Label(kindFilterLabel, systemImage: "tag")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)

            Menu {
                Button("Any Age") { appState.filter.olderThanDays = nil }
                Divider()
                Button("Modified > 30 days ago") { appState.filter.olderThanDays = 30 }
                Button("Modified > 90 days ago") { appState.filter.olderThanDays = 90 }
                Button("Modified > 180 days ago") { appState.filter.olderThanDays = 180 }
                Button("Modified > 1 year ago") { appState.filter.olderThanDays = 365 }
            } label: {
                Label(ageFilterLabel, systemImage: "calendar")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)

            Toggle("Hidden Files", isOn: $bindableState.filter.includeHidden)
                .toggleStyle(.checkbox)
                .font(.caption)

            Spacer()

            if appState.isSearchOrDeepFilterActive || !appState.filter.includeHidden {
                Button("Reset Filters") {
                    appState.searchText = ""
                    appState.filter = ScanFilter()
                }
                .buttonStyle(.reclaimLink)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.25))
    }

    private func unreadableNoticeStrip(count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.slash")
                .font(.caption)
                .foregroundStyle(.orange)
            Text("\(count) protected or unreadable area\(count == 1 ? "" : "s") skipped during scan.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Inspect Gaps…") {
                appState.showUnreadableAreasSheet = true
            }
            .buttonStyle(.reclaimLink(tint: .orange))
            .controlSize(.small)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
        .background(.orange.opacity(0.08))
    }

    private var pendingChangesBanner: some View {
        let count = appState.pendingChangedPathsCount
        return HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                .font(.caption)
                .foregroundStyle(.blue)
            Text("\(count) filesystem change\(count == 1 ? "" : "s") detected")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                appState.incrementalRescan()
            } label: {
                if appState.isIncrementalRescanning {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Refreshing…")
                    }
                } else {
                    Label(appState.l("Refresh Changes"), systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(.reclaimPrimary)
            .controlSize(.small)
            .disabled(appState.isIncrementalRescanning)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.blue.opacity(0.08))
    }

    @ViewBuilder
    private func activeVisualization(tree: ScanTree) -> some View {
        let trimmedSearch = appState.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSearch.isEmpty {
            VStack(spacing: 0) {
                HStack {
                    Text("Search matches under current folder (\(appState.displayedChildren.count))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(.quaternary.opacity(0.15))

                OutlineListView(
                    tree: tree,
                    nodeIDs: appState.displayedChildren,
                    parentAllocatedSize: appState.parentAllocatedSize,
                    selectedNodeID: appState.selectedNodeID,
                    sortColumn: appState.sortColumn,
                    sortAscending: appState.sortAscending,
                    unitStyle: appState.sizeUnitStyle
                )
            }
        } else {
            switch appState.viewMode {
            case .sunburst:
                SunburstView(tree: tree, rootID: appState.currentNodeID)
            case .treemap:
                TreemapView(tree: tree, rootID: appState.currentNodeID)
            case .list:
                OutlineListView(
                    tree: tree,
                    nodeIDs: appState.displayedChildren,
                    parentAllocatedSize: appState.parentAllocatedSize,
                    selectedNodeID: appState.selectedNodeID,
                    sortColumn: appState.sortColumn,
                    sortAscending: appState.sortAscending,
                    unitStyle: appState.sizeUnitStyle
                )
            }
        }
    }

    // MARK: - Filter Labels

    private var minSizeLabel: String {
        guard let minSize = appState.filter.minSize else { return "Size: Any" }
        return "≥ \(appState.formatBytes(minSize))"
    }

    private var kindFilterLabel: String {
        guard let kinds = appState.filter.kinds, !kinds.isEmpty else { return "Type: All" }
        if kinds.count == 1, let first = kinds.first {
            return "Type: \(first.displayName)"
        }
        return "Types: \(kinds.count)"
    }

    private var ageFilterLabel: String {
        guard let days = appState.filter.olderThanDays else { return "Age: Any" }
        return "Older than \(days)d"
    }

    private func toggleKindFilter(_ kind: FileKind) {
        var current = appState.filter.kinds ?? []
        if current.contains(kind) {
            current.remove(kind)
        } else {
            current.insert(kind)
        }
        appState.filter.kinds = current.isEmpty ? nil : current
    }
}
