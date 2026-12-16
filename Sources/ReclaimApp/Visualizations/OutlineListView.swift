import AppKit
import PlatformAbstraction
import ScannerCore
import SwiftUI

struct OutlineListView: NSViewRepresentable {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    let tree: ScanTree
    let nodeIDs: [NodeID]
    let parentAllocatedSize: UInt64
    let selectedNodeID: NodeID
    let sortColumn: SortColumn
    let sortAscending: Bool
    let unitStyle: SizeUnitStyle

    func makeCoordinator() -> Coordinator {
        Coordinator(appState: appState) { path in
            openWindow(id: "main", value: appState.shared.makeNewWindowContext(initialPath: path, autoScan: true))
        }
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let tableView = ReclaimKeyTableView()
        tableView.style = .inset
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsColumnReordering = true
        tableView.allowsColumnResizing = true
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = false
        tableView.rowHeight = 26
        tableView.intercellSpacing = NSSize(width: 8, height: 2)
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        for colSpec in ColumnID.allCases {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(colSpec.rawValue))
            column.title = colSpec.title
            column.width = colSpec.defaultWidth
            column.minWidth = colSpec.minWidth
            column.sortDescriptorPrototype = NSSortDescriptor(key: colSpec.rawValue, ascending: colSpec.defaultAscending)
            if colSpec.isRightAligned {
                column.headerCell.alignment = .right
            }
            tableView.addTableColumn(column)
        }

        let coordinator = context.coordinator
        tableView.delegate = coordinator
        tableView.dataSource = coordinator
        tableView.target = coordinator
        tableView.doubleAction = #selector(Coordinator.handleDoubleClick(_:))
        tableView.onReturnKey = { [weak coordinator] in
            coordinator?.handleReturnKey()
        }
        tableView.onSpaceKey = { [weak coordinator] in
            coordinator?.handleSpaceKey()
        }
        tableView.onDeleteKey = { [weak coordinator] in
            coordinator?.handleDeleteKey()
        }

        let menu = NSMenu()
        menu.delegate = coordinator
        tableView.menu = menu

        scrollView.documentView = tableView
        coordinator.tableView = tableView
        coordinator.update(
            tree: tree,
            nodeIDs: nodeIDs,
            parentAllocatedSize: parentAllocatedSize,
            selectedNodeID: selectedNodeID,
            sortColumn: sortColumn,
            sortAscending: sortAscending,
            unitStyle: unitStyle,
            colorPalette: appState.colorPalette
        )
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.update(
            tree: tree,
            nodeIDs: nodeIDs,
            parentAllocatedSize: parentAllocatedSize,
            selectedNodeID: selectedNodeID,
            sortColumn: sortColumn,
            sortAscending: sortAscending,
            unitStyle: unitStyle,
            colorPalette: appState.colorPalette
        )
    }

    // MARK: - Column Spec

    enum ColumnID: String, CaseIterable {
        case name
        case allocatedSize
        case percentOfParent
        case items
        case modified
        case lastOpened
        case kind

        var title: String {
            switch self {
            case .name: "Name"
            case .allocatedSize: "Size"
            case .percentOfParent: "% of Parent"
            case .items: "Items"
            case .modified: "Modified"
            case .lastOpened: "Last Opened"
            case .kind: "Kind"
            }
        }

        var defaultWidth: CGFloat {
            switch self {
            case .name: 280
            case .allocatedSize: 100
            case .percentOfParent: 92
            case .items: 78
            case .modified: 120
            case .lastOpened: 120
            case .kind: 110
            }
        }

        var minWidth: CGFloat {
            switch self {
            case .name: 150
            case .allocatedSize: 75
            case .percentOfParent: 70
            case .items: 55
            case .modified: 90
            case .lastOpened: 90
            case .kind: 80
            }
        }

        var defaultAscending: Bool {
            switch self {
            case .name, .kind: true
            case .allocatedSize, .percentOfParent, .items, .modified, .lastOpened: false
            }
        }

        var isRightAligned: Bool {
            switch self {
            case .allocatedSize, .percentOfParent, .items: true
            default: false
            }
        }

        var sortColumn: SortColumn {
            switch self {
            case .name: .name
            case .allocatedSize: .allocatedSize
            case .percentOfParent: .percentOfParent
            case .items: .items
            case .modified: .modified
            case .lastOpened: .lastOpened
            case .kind: .kind
            }
        }

        init?(sortColumn: SortColumn) {
            switch sortColumn {
            case .name: self = .name
            case .allocatedSize: self = .allocatedSize
            case .percentOfParent: self = .percentOfParent
            case .items: self = .items
            case .modified: self = .modified
            case .lastOpened: self = .lastOpened
            case .kind: self = .kind
            }
        }
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        private let appState: AppState
        private let onOpenInNewWindow: (String) -> Void
        weak var tableView: NSTableView?

        private var tree: ScanTree?
        private var nodeIDs: [NodeID] = []
        private var parentAllocatedSize: UInt64 = 0
        private var unitStyle: SizeUnitStyle = .decimal
        private var colorPalette: ColorPaletteMode = .standard
        private var isProgrammaticSelection = false
        private var lastDatasetSignature: String = ""

        private lazy var dateFormatter: DateFormatter = {
            let fmt = DateFormatter()
            fmt.dateStyle = .medium
            fmt.timeStyle = .none
            return fmt
        }()

        private lazy var numberFormatter: NumberFormatter = {
            let fmt = NumberFormatter()
            fmt.numberStyle = .decimal
            return fmt
        }()

        init(appState: AppState, onOpenInNewWindow: @escaping (String) -> Void) {
            self.appState = appState
            self.onOpenInNewWindow = onOpenInNewWindow
        }

        func update(
            tree: ScanTree,
            nodeIDs: [NodeID],
            parentAllocatedSize: UInt64,
            selectedNodeID: NodeID,
            sortColumn: SortColumn,
            sortAscending: Bool,
            unitStyle: SizeUnitStyle,
            colorPalette: ColorPaletteMode
        ) {
            self.tree = tree
            self.parentAllocatedSize = parentAllocatedSize
            self.unitStyle = unitStyle
            self.colorPalette = colorPalette

            let sig = "\(parentAllocatedSize)-\(colorPalette.rawValue)-\(tree.scannedAt.timeIntervalSince1970)-\(tree.nodeCount)-\(nodeIDs.count)-\(nodeIDs.first ?? -1)-\(nodeIDs.last ?? -1)-\(sortColumn.rawValue)-\(sortAscending)-\(unitStyle.rawValue)"
            let dataChanged = sig != lastDatasetSignature || self.nodeIDs != nodeIDs
            self.nodeIDs = nodeIDs

            guard let tableView else { return }

            if dataChanged {
                lastDatasetSignature = sig
                isProgrammaticSelection = true
                tableView.reloadData()
                isProgrammaticSelection = false
            }

            if let colID = ColumnID(sortColumn: sortColumn) {
                let desired = [NSSortDescriptor(key: colID.rawValue, ascending: sortAscending)]
                if tableView.sortDescriptors != desired {
                    tableView.sortDescriptors = desired
                }
            }

            syncSelection(to: selectedNodeID)
        }

        private func syncSelection(to selectedNodeID: NodeID) {
            guard let tableView else { return }
            isProgrammaticSelection = true
            defer { isProgrammaticSelection = false }

            if let row = nodeIDs.firstIndex(of: selectedNodeID) {
                if tableView.selectedRow != row {
                    tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                    tableView.scrollRowToVisible(row)
                }
            } else if tableView.selectedRow != -1 {
                tableView.deselectAll(nil)
            }
        }

        // MARK: NSTableViewDataSource

        func numberOfRows(in tableView: NSTableView) -> Int {
            nodeIDs.count
        }

        func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
            guard let first = tableView.sortDescriptors.first,
                  let key = first.key,
                  let col = ColumnID(rawValue: key) else { return }
            appState.sortColumn = col.sortColumn
            appState.sortAscending = first.ascending
        }

        // MARK: NSTableViewDelegate

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            let rowID = NSUserInterfaceItemIdentifier("PercentageBarRowView")
            let rowView: PercentageBarTableRowView
            if let reused = tableView.makeView(withIdentifier: rowID, owner: self) as? PercentageBarTableRowView {
                rowView = reused
            } else {
                rowView = PercentageBarTableRowView()
                rowView.identifier = rowID
            }

            if let tree, row >= 0 && row < nodeIDs.count,
               let node = tree.node(id: nodeIDs[row]),
               !node.isCloudPlaceholder,
               parentAllocatedSize > 0 {
                rowView.percentageFraction = min(1.0, Double(node.allocatedSize) / Double(parentAllocatedSize))
                rowView.barColor = NSColor(ReclaimPalette.color(forFolderIndex: row, mode: colorPalette))
            } else {
                rowView.percentageFraction = 0
            }
            return rowView
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isProgrammaticSelection, let tableView else { return }
            let row = tableView.selectedRow
            if row >= 0 && row < nodeIDs.count {
                appState.selectNode(nodeIDs[row])
            }
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let tree, row >= 0 && row < nodeIDs.count, let tableColumn else { return nil }
            let nodeID = nodeIDs[row]
            guard let node = tree.node(id: nodeID) else { return nil }
            let colID = ColumnID(rawValue: tableColumn.identifier.rawValue) ?? .name

            if colID == .name {
                return makeNameCell(tableView: tableView, tree: tree, nodeID: nodeID, node: node)
            }

            let cellID = NSUserInterfaceItemIdentifier("TextCell-\(colID.rawValue)")
            let cell: NSTableCellView
            if let reused = tableView.makeView(withIdentifier: cellID, owner: self) as? NSTableCellView {
                cell = reused
            } else {
                cell = NSTableCellView()
                cell.identifier = cellID
                let tf = NSTextField(labelWithString: "")
                tf.translatesAutoresizingMaskIntoConstraints = false
                tf.lineBreakMode = .byTruncatingMiddle
                tf.font = colID.isRightAligned
                    ? NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
                    : NSFont.systemFont(ofSize: NSFont.systemFontSize)
                tf.alignment = colID.isRightAligned ? .right : .left
                cell.addSubview(tf)
                cell.textField = tf
                NSLayoutConstraint.activate([
                    tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                    tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                    tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            }

            let tf = cell.textField
            switch colID {
            case .name:
                break
            case .allocatedSize:
                if node.isCloudPlaceholder {
                    tf?.stringValue = "0 B (Cloud)"
                    tf?.textColor = .secondaryLabelColor
                } else {
                    tf?.stringValue = ByteFormatting.format(node.allocatedSize, unitStyle: unitStyle)
                    tf?.textColor = .labelColor
                }
            case .percentOfParent:
                let pct = parentAllocatedSize > 0
                    ? (Double(node.allocatedSize) / Double(parentAllocatedSize)) * 100.0
                    : 0.0
                tf?.stringValue = String(format: "%.1f%%", pct)
                tf?.textColor = .secondaryLabelColor
            case .items:
                tf?.stringValue = node.isDirectory
                    ? (numberFormatter.string(from: NSNumber(value: node.itemCount)) ?? "\(node.itemCount)")
                    : "—"
                tf?.textColor = .secondaryLabelColor
            case .modified:
                tf?.stringValue = node.modificationTime > 0 ? dateFormatter.string(from: node.modificationDate) : "—"
                tf?.textColor = .secondaryLabelColor
            case .lastOpened:
                tf?.stringValue = node.lastAccessTime > 0 ? dateFormatter.string(from: node.lastAccessDate) : "—"
                tf?.textColor = .secondaryLabelColor
            case .kind:
                tf?.stringValue = node.kind.displayName
                tf?.textColor = .secondaryLabelColor
            }

            return cell
        }

        private func makeNameCell(tableView: NSTableView, tree: ScanTree, nodeID: NodeID, node: ScanNode) -> NSView {
            let cellID = NSUserInterfaceItemIdentifier("NameCell")
            let cell: NSTableCellView
            if let reused = tableView.makeView(withIdentifier: cellID, owner: self) as? NSTableCellView {
                cell = reused
            } else {
                cell = NSTableCellView()
                cell.identifier = cellID
                let iv = NSImageView()
                iv.translatesAutoresizingMaskIntoConstraints = false
                iv.imageScaling = .scaleProportionallyDown

                let tf = NSTextField(labelWithString: "")
                tf.translatesAutoresizingMaskIntoConstraints = false
                tf.lineBreakMode = .byTruncatingMiddle
                tf.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)

                cell.addSubview(iv)
                cell.addSubview(tf)
                cell.imageView = iv
                cell.textField = tf

                NSLayoutConstraint.activate([
                    iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                    iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                    iv.widthAnchor.constraint(equalToConstant: 16),
                    iv.heightAnchor.constraint(equalToConstant: 16),
                    tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 6),
                    tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                    tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            }

            let name = tree.name(of: nodeID)
            let path = tree.path(of: nodeID)
            var displayName = name
            if node.isUnreadable {
                displayName += " (Unreadable)"
            } else if node.isCloneOrSparse {
                displayName += " [Clone]"
            }
            cell.textField?.stringValue = displayName
            cell.textField?.textColor = node.isHidden ? .secondaryLabelColor : .labelColor

            let icon = NSWorkspace.shared.icon(forFile: path)
            icon.size = NSSize(width: 16, height: 16)
            cell.imageView?.image = icon
            return cell
        }

        // MARK: Actions & Keyboard

        @objc func handleDoubleClick(_ sender: Any?) {
            handleReturnKey()
        }

        func handleReturnKey() {
            guard let tableView, let tree else { return }
            let row = tableView.selectedRow
            guard row >= 0 && row < nodeIDs.count else { return }
            let nodeID = nodeIDs[row]
            if tree.node(id: nodeID)?.isDirectory == true {
                appState.drillInto(nodeID)
            } else {
                appState.selectNode(nodeID)
                appState.toggleQuickLookForSelection()
            }
        }

        func handleSpaceKey() {
            guard let tableView, let tree else { return }
            let row = tableView.selectedRow
            guard row >= 0 && row < nodeIDs.count else { return }
            let nodeID = nodeIDs[row]
            appState.selectNode(nodeID)
            QuickLookCoordinator.shared.togglePreview(for: tree.path(of: nodeID))
        }

        func handleDeleteKey() {
            guard let tableView else { return }
            let row = tableView.selectedRow
            guard row >= 0 && row < nodeIDs.count else { return }
            appState.addToCollector(nodeID: nodeIDs[row])
        }

        // MARK: Context Menu

        func menuNeedsUpdate(_ menu: NSMenu) {
            menu.removeAllItems()
            guard let tableView, let tree else { return }
            let clickedRow = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
            guard clickedRow >= 0 && clickedRow < nodeIDs.count else { return }

            let nodeID = nodeIDs[clickedRow]
            if tableView.selectedRow != clickedRow {
                tableView.selectRowIndexes(IndexSet(integer: clickedRow), byExtendingSelection: false)
                appState.selectNode(nodeID)
            }

            let path = tree.path(of: nodeID)
            if tree.node(id: nodeID)?.isDirectory == true {
                let openItem = NSMenuItem(title: "Open Folder in Reclaim", action: #selector(menuDrillIn(_:)), keyEquivalent: "")
                openItem.target = self
                openItem.representedObject = NSNumber(value: nodeID)
                menu.addItem(openItem)

                let newWinItem = NSMenuItem(title: appState.l("Open in New Window"), action: #selector(menuOpenInNewWindow(_:)), keyEquivalent: "")
                newWinItem.target = self
                newWinItem.representedObject = path
                menu.addItem(newWinItem)
            }

            let qlItem = NSMenuItem(title: "Quick Look", action: #selector(menuQuickLook(_:)), keyEquivalent: "")
            qlItem.target = self
            qlItem.representedObject = path
            menu.addItem(qlItem)

            let revealItem = NSMenuItem(title: "Reveal in Finder", action: #selector(menuReveal(_:)), keyEquivalent: "")
            revealItem.target = self
            revealItem.representedObject = path
            menu.addItem(revealItem)

            let copyItem = NSMenuItem(title: "Copy Path", action: #selector(menuCopyPath(_:)), keyEquivalent: "")
            copyItem.target = self
            copyItem.representedObject = path
            menu.addItem(copyItem)

            menu.addItem(NSMenuItem.separator())

            if path.lowercased().hasSuffix(".app") {
                let uninstallItem = NSMenuItem(title: "Uninstall & Check Leftovers…", action: #selector(menuUninstallApp(_:)), keyEquivalent: "")
                uninstallItem.target = self
                uninstallItem.representedObject = path
                menu.addItem(uninstallItem)
            } else {
                let collectItem = NSMenuItem(title: "Add to Collector", action: #selector(menuAddToCollector(_:)), keyEquivalent: "")
                collectItem.target = self
                collectItem.representedObject = NSNumber(value: nodeID)
                menu.addItem(collectItem)
            }
        }

        @objc private func menuDrillIn(_ sender: NSMenuItem) {
            if let num = sender.representedObject as? NSNumber {
                appState.drillInto(NodeID(num.int32Value))
            }
        }

        @objc private func menuOpenInNewWindow(_ sender: NSMenuItem) {
            if let path = sender.representedObject as? String {
                onOpenInNewWindow(path)
            }
        }

        @objc private func menuQuickLook(_ sender: NSMenuItem) {
            if let path = sender.representedObject as? String {
                QuickLookCoordinator.shared.openPreview(for: path)
            }
        }

        @objc private func menuReveal(_ sender: NSMenuItem) {
            if let path = sender.representedObject as? String {
                appState.permissionsProvider.revealInFileBrowser(path: path)
            }
        }

        @objc private func menuCopyPath(_ sender: NSMenuItem) {
            if let path = sender.representedObject as? String {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(path, forType: .string)
            }
        }

        @objc private func menuUninstallApp(_ sender: NSMenuItem) {
            if let path = sender.representedObject as? String {
                appState.openInPage(.appUninstall(path))
            }
        }

        @objc private func menuAddToCollector(_ sender: NSMenuItem) {
            if let num = sender.representedObject as? NSNumber {
                appState.addToCollector(nodeID: NodeID(num.int32Value))
            }
        }
    }
}

private final class PercentageBarTableRowView: NSTableRowView {
    var percentageFraction: Double = 0 {
        didSet {
            if abs(oldValue - percentageFraction) > 0.0005 {
                needsDisplay = true
            }
        }
    }

    var barColor: NSColor = .controlAccentColor {
        didSet {
            if oldValue != barColor {
                needsDisplay = true
            }
        }
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)

        guard !isSelected, percentageFraction > 0.0005, bounds.width > 4, bounds.height > 2 else {
            return
        }

        let barRect = bounds.insetBy(dx: 0, dy: 1)
        let fillWidth = max(3, barRect.width * CGFloat(min(1.0, max(0.0, percentageFraction))))
        let fillRect = NSRect(x: barRect.minX, y: barRect.minY, width: fillWidth, height: barRect.height)

        let clipPath = NSBezierPath(roundedRect: barRect, xRadius: 6, yRadius: 6)
        NSGraphicsContext.saveGraphicsState()
        clipPath.addClip()

        barColor.withAlphaComponent(0.14).setFill()
        fillRect.fill()

        if fillWidth >= 4 {
            let indicatorRect = NSRect(x: fillRect.maxX - 1.5, y: barRect.minY, width: 1.5, height: barRect.height)
            barColor.withAlphaComponent(0.34).setFill()
            indicatorRect.fill()
        }

        NSGraphicsContext.restoreGraphicsState()
    }
}

private final class ReclaimKeyTableView: NSTableView {
    var onReturnKey: (() -> Void)?
    var onSpaceKey: (() -> Void)?
    var onDeleteKey: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: // Return / Enter
            onReturnKey?()
        case 49: // Space
            onSpaceKey?()
        case 51, 117: // Backspace / Forward Delete
            onDeleteKey?()
        default:
            super.keyDown(with: event)
        }
    }
}
