import AppKit
import Islands
import SwiftUI

/// The drag payload between panes: what `PaneInput.drop` needs.
struct DragPayload: Codable {
    var side: String
    var conn: UInt64
    var dir: Data
    var names: [Data]
    var elevated: Bool

    init(_ d: Dragged) {
        side = d.side == .left ? "left" : "right"
        conn = d.conn
        dir = d.dir
        names = d.names
        elevated = d.elevated
    }

    var dragged: Dragged {
        Dragged(side: side == "left" ? .left : .right, conn: conn, dir: dir, names: names, elevated: elevated)
    }
}

extension NSPasteboard.PasteboardType {
    static let translocatorFiles = NSPasteboard.PasteboardType("dev.translocator.files")
}

/// A pane's file list: an AppKit table over the core's rows.
///
/// The table never owns a selection or a cursor of its own: clicks and
/// keys go to the core, and the rows are drawn from `PaneSnapshot.cursor`
/// and the rows fetched by range, which are cached until the pane's
/// `listing_version` moves.
struct FileTable: NSViewRepresentable {
    let side: Side
    let pane: PaneSnapshot
    let general: GeneralSettings
    let facets: FolderFacets
    /// The names, sizes and dates alone, in the middle of a wide pane.
    let bare: Bool
    static let bareWidth: CGFloat = 820
    /// Read here so that a change of theme updates the list.
    var colors = Theme.shared.colors
    @Environment(AppStore.self) private var store

    func makeCoordinator() -> FileTableCoordinator {
        FileTableCoordinator(side: side, store: store)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = context.coordinator.makeScroll(compact: false)
        context.coordinator.apply(bare: bare)
        context.coordinator.apply(colors: colors, facets: facets)
        context.coordinator.apply(pane: pane, general: general)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.apply(bare: bare)
        context.coordinator.apply(colors: colors, facets: facets)
        context.coordinator.apply(pane: pane, general: general)
    }
}

enum FileColumn: String, CaseIterable {
    case name, ext, size, date, mode
    /// Nothing: the room between the last column and the pane's edge.
    case edge

    var identifier: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier(rawValue) }

    var title: String {
        switch self {
        case .name: "Name"
        case .ext: "Ext"
        case .size: "Size"
        case .date: "Modified"
        case .mode: "Permissions"
        case .edge: ""
        }
    }

    var width: CGFloat {
        switch self {
        case .name: 240
        case .ext: 52
        case .size: 74
        case .date: 116
        case .mode: 92
        case .edge: 6
        }
    }

    var alignment: NSTextAlignment {
        switch self {
        case .size, .date, .mode: .right
        default: .left
        }
    }

    var sortKey: SortKey? {
        switch self {
        case .name: .name
        case .ext: .ext
        case .size: .size
        case .date: .modified
        case .mode, .edge: nil
        }
    }

    init?(_ identifier: NSUserInterfaceItemIdentifier?) {
        guard let raw = identifier?.rawValue, let column = FileColumn(rawValue: raw) else { return nil }
        self = column
    }
}

@MainActor
final class FileTableCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let side: Side
    unowned let store: AppStore
    weak var table: FileTableView?

    private(set) var pane: PaneSnapshot?
    private var general: GeneralSettings?
    private var colors: Shades?
    private var facets = FolderFacets()
    private let shade = CursorShade()
    private var cache: [Int: Row] = [:]
    private static let page = 64
    /// Set while the table's selection is made to follow the core's cursor,
    /// so that change is not taken for the user's.
    private var mirroring = false
    private var keyObservers: [NSObjectProtocol] = []

    /// One column of names and no header: the pane's own column in the
    /// column view.
    private(set) var compact = false
    /// Neither the header nor the columns that say little.
    private var bare = false
    private let header = FileTableHeader()

    init(side: Side, store: AppStore) {
        self.side = side
        self.store = store
    }

    /// The table in its scroll view, registered as the pane's keyboard view.
    func makeScroll(compact: Bool) -> NSScrollView {
        self.compact = compact
        let table = FileTableView()
        table.coordinator = self
        self.table = table
        table.dataSource = self
        table.delegate = self
        table.headerView = compact ? nil : header
        table.cornerView = nil
        table.style = .fullWidth
        table.selectionHighlightStyle = .none
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.allowsColumnReordering = false
        table.usesAlternatingRowBackgroundColors = false
        table.intercellSpacing = NSSize(width: 8, height: 0)
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.backgroundColor = .clear
        table.draggingDestinationFeedbackStyle = .none
        table.registerForDraggedTypes(PaneDrop.types)
        table.setDraggingSourceOperationMask([.copy], forLocal: false)
        table.setAccessibilityLabel("\(side.name) pane files")
        for column in compact ? [.name] : FileColumn.allCases {
            let col = NSTableColumn(identifier: column.identifier)
            col.headerCell = FileTableHeaderCell(textCell: column.title)
            col.headerCell.alignment = column.alignment
            col.width = column.width
            col.minWidth = column == .name ? 60 : column == .edge ? column.width : 30
            col.resizingMask = column == .name || column == .edge ? [] : .userResizingMask
            table.addTableColumn(col)
        }
        shade.attach(to: table)
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        scroll.postsFrameChangedNotifications = true
        observeWidth(of: scroll)
        store.register(table, for: side)
        return scroll
    }

    /// The list has the keyboard, in the key window.
    var focused: Bool {
        guard let table, let window = table.window else { return false }
        return window.firstResponder === table && window.isKeyWindow
    }

    // ----- taking in a snapshot -----------------------------------------------

    func apply(bare next: Bool) {
        guard let table, next != bare else { return }
        bare = next
        table.headerView = next ? nil : header
        updateColumns()
    }

    /// The theme, and what the folders of this place are coloured in.
    func apply(colors next: Shades, facets nextFacets: FolderFacets) {
        guard let table, next != colors || nextFacets != facets else { return }
        let first = colors == nil
        colors = next
        facets = nextFacets
        header.colors = next
        shade.paint(next, focused: focused)
        paintDrop()
        if !first { table.reloadData() }
    }

    func apply(pane next: PaneSnapshot, general nextGeneral: GeneralSettings) {
        guard let table else { return }
        let old = pane
        pane = next
        var reload = old == nil || old!.listingVersion != next.listingVersion || old!.rowCount != next.rowCount
            || old!.tabId != next.tabId
        if general != nextGeneral {
            if general?.rowHeight != nextGeneral.rowHeight {
                table.rowHeight = CGFloat(nextGeneral.rowHeight)
            }
            if general?.fontSize != nextGeneral.fontSize || general?.showIcons != nextGeneral.showIcons {
                reload = true
                header.icons = nextGeneral.showIcons
                fitColumns(fontSize: CGFloat(nextGeneral.fontSize))
            }
            general = nextGeneral
        }
        if old?.sortKey != next.sortKey || old?.sortDescending != next.sortDescending || old == nil {
            updateSortIndicator()
        }
        // Reloading may drop or move the table's selection: that is the
        // table's doing, not a choice to send back.
        mirroring = true
        defer { mirroring = false }
        if reload {
            cache.removeAll(keepingCapacity: true)
            table.reloadData()
        }
        fitName()
        let cursor = Int(next.cursor)
        // The same folder in the same tab: the shade goes on from its row.
        let same = old?.tabId == next.tabId && old?.path == next.path && old?.conn == next.conn
        placeShade(moving: same)
        if cursor < Int(next.rowCount) {
            let moved = reload || old?.cursor != next.cursor
            if moved { table.scrollRowToVisible(cursor) }
            // VoiceOver follows the selection; the cursor is a shade of its
            // own. Put back too when a choice of row was not taken.
            if moved || table.selectedRow != cursor {
                table.selectRowIndexes(IndexSet(integer: cursor), byExtendingSelection: false)
            }
        }
    }

    private func placeShade(moving: Bool) {
        guard let table, let pane else { return }
        let cursor = Int(pane.cursor)
        let rect = cursor < Int(pane.rowCount) ? table.rect(ofRow: cursor).insetBy(dx: Island.Row.inset, dy: 0) : nil
        shade.place(rect, moving: moving)
    }

    /// Something that can be dropped here is over the list.
    var isDropTarget = false {
        didSet { if isDropTarget != oldValue { paintDrop() } }
    }

    private func paintDrop() {
        guard let scroll = table?.enclosingScrollView, let colors else { return }
        scroll.drawsBackground = isDropTarget
        scroll.backgroundColor = isDropTarget ? colors.selection : .clear
    }

    func focusChanged() {
        guard let colors else { return }
        shade.paint(colors, focused: focused)
        store.listFocusChanged(side, focused: focused)
    }

    func observeWidth(of scroll: NSScrollView) {
        let center = NotificationCenter.default
        keyObservers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: scroll, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.updateColumns() }
        })
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            keyObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let window = (note.object as AnyObject?).map(ObjectIdentifier.init)
                MainActor.assumeIsolated {
                    guard let self, let window, window == self.table?.window.map(ObjectIdentifier.init) else { return }
                    self.focusChanged()
                }
            })
        }
    }

    /// Drops columns in narrow panes: Permissions, then Modified, then Ext.
    func updateColumns() {
        guard let table, let scroll = table.enclosingScrollView else { return }
        let width = scroll.frame.width
        if !compact {
            let n = width < 360 ? 3 : width < 470 ? 2 : width < 590 ? 1 : 0
            for (column, hidden) in [(FileColumn.mode, bare || n >= 1), (.date, n >= 2), (.ext, bare || n >= 3)] {
                guard let column = table.tableColumn(withIdentifier: column.identifier), column.isHidden != hidden else { continue }
                column.isHidden = hidden
            }
            // The scroller stays at the pane's edge.
            let side = bare ? max(((width - FileTable.bareWidth) / 2).rounded(), 0) : 0
            if scroll.contentInsets.left != side {
                scroll.contentInsets = NSEdgeInsets(top: 0, left: side, bottom: 0, right: side)
                scroll.scrollerInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: -side)
            }
        }
        fitName()
    }

    /// The names take what the other columns leave.
    private func fitName() {
        guard let table, let scroll = table.enclosingScrollView,
              let name = table.tableColumn(withIdentifier: FileColumn.name.identifier) else { return }
        let shown = table.tableColumns.filter { !$0.isHidden }
        let others = shown.filter { $0 !== name }.reduce(0) { $0 + $1.width }
        let insets = scroll.contentInsets.left + scroll.contentInsets.right
        let room = scroll.contentSize.width - insets - others - table.intercellSpacing.width * CGFloat(shown.count)
        let width = max(room, name.minWidth)
        guard abs(name.width - width) > 0.5 else { return }
        name.width = width
        placeShade(moving: false)
    }

    func tableViewColumnDidResize(_ notification: Notification) {
        guard (notification.userInfo?["NSTableColumn"] as? NSTableColumn)?.identifier != FileColumn.name.identifier else { return }
        fitName()
    }

    /// Widths that fit what the fixed columns hold at this font size.
    private func fitColumns(fontSize: CGFloat) {
        guard let table else { return }
        func width(_ sample: String, _ font: NSFont) -> CGFloat {
            ceil((sample as NSString).size(withAttributes: [.font: font]).width) + 10
        }
        let small = RowStyle.small(fontSize)
        let digits = NSFont.monospacedDigitSystemFont(ofSize: small, weight: .regular)
        let mono = NSFont.monospacedSystemFont(ofSize: small - 1, weight: .regular)
        let widths: [FileColumn: CGFloat] = [
            .ext: width("ext.", .systemFont(ofSize: small)) + 14,
            .size: width("999.9 MB", digits),
            .date: width("10/15/2026 12:32 PM", digits),
            .mode: width("drwxrwxrwx", mono),
        ]
        for (column, w) in widths {
            table.tableColumn(withIdentifier: column.identifier)?.width = max(w, column.width)
        }
        fitName()
    }

    private func updateSortIndicator() {
        guard let table, let pane else { return }
        for column in table.tableColumns {
            let key = FileColumn(column.identifier)?.sortKey
            (column.headerCell as? FileTableHeaderCell)?.sorted = key != nil && key == pane.sortKey ? pane.sortDescending : nil
        }
        table.headerView?.needsDisplay = true
    }

    // ----- rows ---------------------------------------------------------------

    func row(_ ix: Int) -> Row? {
        if let row = cache[ix] { return row }
        guard let pane, ix >= 0, ix < Int(pane.rowCount) else { return nil }
        if cache.count > 4096 { cache.removeAll(keepingCapacity: true) }
        let start = (ix / Self.page) * Self.page
        for row in store.core.rows(side: side, start: UInt32(start), count: UInt32(Self.page)) {
            cache[Int(row.index)] = row
        }
        return cache[ix]
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        Int(pane?.rowCount ?? 0)
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view = (tableView.makeView(withIdentifier: FileRowView.identifier, owner: nil) as? FileRowView) ?? FileRowView()
        view.identifier = FileRowView.identifier
        configure(view, row: row)
        return view
    }

    private func configure(_ view: FileRowView, row ix: Int) {
        let marked = row(ix)?.marked ?? false
        view.show(marked: marked, above: marked && (row(ix - 1)?.marked ?? false),
                  below: marked && (row(ix + 1)?.marked ?? false), colors: colors ?? Theme.shared.colors)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row ix: Int) -> NSView? {
        guard let column = FileColumn(tableColumn?.identifier), column != .edge, let row = row(ix), let general else { return nil }
        let style = RowStyle(row: row, fontSize: CGFloat(general.fontSize), colors: colors ?? Theme.shared.colors, facets: facets)
        if column == .name {
            let cell = (tableView.makeView(withIdentifier: NameCell.identifier, owner: nil) as? NameCell) ?? NameCell()
            cell.show(row, style: style, icons: general.showIcons, chevron: compact)
            return cell
        }
        let cell = (tableView.makeView(withIdentifier: TextCell.identifier, owner: nil) as? TextCell) ?? TextCell()
        cell.show(column, row, style: style)
        return cell
    }

    func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {
        guard let key = FileColumn(tableColumn.identifier)?.sortKey else { return }
        store.pane(side, .sortBy(key: key))
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        true
    }

    /// The selection mirrors the cursor. Clicks and keys never reach the
    /// table's own selection (the view takes them), so a change made by
    /// anyone else — VoiceOver or another Accessibility client setting a
    /// row's AXSelected — is a choice of row: it goes to the core as the
    /// plain click it stands for, and the cursor comes back in the next
    /// snapshot.
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !mirroring, let table, let pane else { return }
        let row = table.selectedRow
        guard row >= 0, row < Int(pane.rowCount), row != Int(pane.cursor) else { return }
        store.pane(side, .click(row: UInt32(row), toggle: false, range: false))
    }

    // ----- drops --------------------------------------------------------------

    func tableView(
        _ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
        proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
        let operation = PaneDrop.validate(info, side: side)
        if !operation.isEmpty { tableView.setDropRow(-1, dropOperation: .on) }
        return operation
    }

    func tableView(
        _ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        PaneDrop.accept(info, side: side, store: store)
    }
}

/// How a row is drawn: the name solid, all else quiet. The cursor changes
/// nothing in it, so walking a list redraws no row.
struct RowStyle {
    let row: Row
    let fontSize: CGFloat
    let colors: Shades
    let facets: FolderFacets

    /// Of everything but the name.
    static func small(_ size: CGFloat) -> CGFloat { max(size - 1, 10) }

    var text: NSColor { row.hidden || row.isParent ? colors.dim : colors.text }
    var muted: NSColor { colors.dim }

    var icon: NSColor {
        if row.marked { return colors.accent }
        let color = row.isDir && !row.isParent ? colors.icon(facets.of(row.name)) : colors.dim
        return row.hidden ? color.withAlphaComponent(0.6) : color
    }

    var font: NSFont { .systemFont(ofSize: fontSize, weight: .semibold) }
}

/// The ground of a marked row, one shape with the marked rows next to it,
/// and the shade under the pointer.
final class FileRowView: NSTableRowView {
    static let identifier = NSUserInterfaceItemIdentifier("FileRow")
    private let ground = CALayer()
    private let hover = CALayer()
    private var tracking: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for shade in [hover, ground] {
            shade.cornerRadius = Island.Radius.row
            shade.cornerCurve = .continuous
            shade.actions = ["position": NSNull(), "bounds": NSNull(), "cornerRadius": NSNull(), "maskedCorners": NSNull()]
            shade.opacity = 0
            layer?.addSublayer(shade)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(marked: Bool, above: Bool, below: Bool, colors: Shades) {
        // At once: the view may have been another row's a moment ago.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ground.backgroundColor = colors.selection.cgColor
        ground.opacity = marked ? 1 : 0
        hover.backgroundColor = colors.rowHover.cgColor
        // The row's layer is flipped, as the row is: "min y" is its top.
        var corners: CACornerMask = []
        if !above { corners.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner]) }
        if !below { corners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
        ground.maskedCorners = corners
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let rect = bounds.insetBy(dx: Island.Row.inset, dy: 0)
        ground.frame = rect
        hover.frame = rect
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .assumeInside], owner: self)
        addTrackingArea(area)
        tracking = area
        let inside = window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) && $0.isKeyWindow } ?? false
        light(inside)
    }

    override func mouseEntered(with event: NSEvent) { light(true) }
    override func mouseExited(with event: NSEvent) { light(false) }

    override func prepareForReuse() {
        super.prepareForReuse()
        light(false)
    }

    private func light(_ on: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(Motion.shared.fades ? Island.Motion.shade : 0)
        hover.opacity = on ? 1 : 0
        CATransaction.commit()
    }

    override func drawBackground(in dirtyRect: NSRect) {}
    override func drawSelection(in dirtyRect: NSRect) {}
    override func drawSeparator(in dirtyRect: NSRect) {}
}

/// The names of the columns: 28 high, small and quiet, on the host itself.
final class FileTableHeader: NSTableHeaderView {
    var colors: Shades? { didSet { needsDisplay = true } }
    /// The names stand over the names of the files, after their icons.
    var icons = true { didSet { needsDisplay = true } }

    init() { super.init(frame: NSRect(x: 0, y: 0, width: 100, height: Island.Base.head)) }

    required init?(coder: NSCoder) { fatalError() }

    override var allowsVibrancy: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let tableView, let colors else { return }
        // The rows go under it.
        colors.host.setFill()
        bounds.fill()
        for (ix, column) in tableView.tableColumns.enumerated() where !column.isHidden {
            guard let cell = column.headerCell as? FileTableHeaderCell else { continue }
            var rect = headerRect(ofColumn: ix).insetBy(dx: tableView.intercellSpacing.width / 2, dy: 0)
            if FileColumn(column.identifier) == .name {
                // A label's text begins 2 inside it.
                let text = NameCell.text(icons: icons) + 2
                rect = NSRect(x: rect.minX + text, y: rect.minY, width: rect.width - text, height: rect.height)
            }
            cell.draw(in: rect, colors: colors)
        }
    }
}

final class FileTableHeaderCell: NSTableHeaderCell {
    /// Sorted by this column, and whether from the largest down.
    var sorted: Bool?

    func draw(in rect: NSRect, colors: Shades) {
        let title = NSMutableAttributedString(string: stringValue, attributes: [
            .font: Island.Text.caption.native, .foregroundColor: sorted == nil ? colors.dim : colors.text,
        ])
        if let sorted {
            let config = NSImage.SymbolConfiguration(pointSize: Island.Icon.small, weight: .semibold)
                .applying(.init(paletteColors: [colors.dim]))
            if let arrow = symbolImage(sorted ? "chevron.down" : "chevron.up")?.withSymbolConfiguration(config) {
                let mark = NSTextAttachment()
                mark.image = arrow
                mark.bounds = NSRect(x: 0, y: 0, width: arrow.size.width, height: arrow.size.height)
                title.append(NSAttributedString(string: " "))
                title.append(NSAttributedString(attachment: mark))
            }
        }
        let size = title.size()
        let x = alignment == .right ? max(rect.maxX - size.width, rect.minX) : rect.minX
        title.draw(in: NSRect(x: x, y: rect.midY - size.height / 2, width: min(size.width + 1, rect.maxX - x), height: size.height))
    }
}

@MainActor
private func label() -> NSTextField {
    let field = NSTextField(labelWithString: "")
    field.lineBreakMode = .byTruncatingTail
    field.translatesAutoresizingMaskIntoConstraints = false
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return field
}

final class NameCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("NameCell")
    /// The icon's middle is under the middle of the bar's first button, and
    /// the name begins where the bar's name does after it.
    private static let iconBox: CGFloat = 8
    static func text(icons: Bool) -> CGFloat { icons ? iconBox + Island.Row.iconBox + 10 : iconBox + 4 }

    private let icon = NSImageView()
    private let name = label()
    private let link = label()
    /// After a folder's name in the column view: there is more to the right.
    private let chevron = NSImageView()
    private var nameLeading: NSLayoutConstraint!
    private var chevronWidth: NSLayoutConstraint!

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.imageScaling = .scaleNone
        link.setContentHuggingPriority(.required, for: .horizontal)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.imageScaling = .scaleNone
        chevron.isHidden = true
        for view in [icon, name, link, chevron] { addSubview(view) }
        nameLeading = name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.text(icons: true))
        chevronWidth = chevron.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.iconBox),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: Island.Row.iconBox),
            nameLeading,
            name.centerYAnchor.constraint(equalTo: centerYAnchor),
            link.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 6),
            link.firstBaselineAnchor.constraint(equalTo: name.firstBaselineAnchor),
            link.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -2),
            link.widthAnchor.constraint(lessThanOrEqualToConstant: 220),
            name.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -2),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Island.Row.inset),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevronWidth,
        ])
        textField = name
        imageView = icon
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ row: Row, style: RowStyle, icons: Bool, chevron folder: Bool = false) {
        name.stringValue = row.name
        name.font = style.font
        name.textColor = style.text
        link.stringValue = row.link ?? ""
        link.isHidden = row.link == nil
        link.font = .systemFont(ofSize: RowStyle.small(style.fontSize))
        link.textColor = style.muted
        icon.isHidden = !icons
        nameLeading.constant = Self.text(icons: icons)
        if icons {
            let config = NSImage.SymbolConfiguration(pointSize: style.fontSize - 0.5, weight: .regular)
            icon.image = symbolImage(row.symbol)?.withSymbolConfiguration(config)
            icon.contentTintColor = style.icon
        }
        let more = folder && row.isDir && !row.isParent
        chevron.isHidden = !more
        chevronWidth.constant = more ? 9 : 0
        if more {
            let config = NSImage.SymbolConfiguration(pointSize: Island.Icon.small, weight: .semibold)
            chevron.image = symbolImage("chevron.right")?.withSymbolConfiguration(config)
            chevron.contentTintColor = style.colors.faint
        }
        setAccessibilityLabel(row.spoken)
    }
}

extension Row {
    /// What VoiceOver says of it.
    var spoken: String {
        var out = isParent ? "Enclosing folder" : name
        if isDir && !isParent { out += ", folder" }
        if marked { out += ", marked" }
        return out
    }
}

final class TextCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("TextCell")
    private let field = label()

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor),
            field.trailingAnchor.constraint(equalTo: trailingAnchor),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        textField = field
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ column: FileColumn, _ row: Row, style: RowStyle) {
        let small = RowStyle.small(style.fontSize)
        field.textColor = style.muted
        switch column {
        case .ext:
            field.stringValue = row.ext
            field.font = .systemFont(ofSize: small)
        case .size:
            // The icon says that it is a folder; its size once it's counted.
            field.stringValue = row.isParent || row.size == "DIR" ? "" : row.size
            field.font = .monospacedDigitSystemFont(ofSize: small, weight: .regular)
        case .date:
            field.stringValue = row.date
            field.font = .monospacedDigitSystemFont(ofSize: small, weight: .regular)
        case .mode:
            field.stringValue = row.mode
            field.font = .monospacedSystemFont(ofSize: small - 1, weight: .regular)
        case .name, .edge:
            break
        }
        field.alignment = column.alignment
    }
}
