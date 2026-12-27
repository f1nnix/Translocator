import AppKit
import Islands
import SwiftUI

/// One file pane: its bar, the tabs, the saved folders, the filter, the
/// files and what the core says of them. In zen mode the saved folders go,
/// and the last is there only while something is marked.
struct PaneView: View {
    let side: Side
    /// Kept free at the left of the bar.
    let room: CGFloat
    @Environment(AppStore.self) private var store

    var body: some View {
        let pane = store.pane(side)
        let tabs = pane.tabTitles.count > 1
        let zen = store.window.zen
        let places = !pane.places.isEmpty && !zen
        let foot = !zen || pane.markedCount > 0
        VStack(spacing: 0) {
            PaneBar(side: side, pane: pane, room: room)
            VStack(spacing: 0) {
                if tabs {
                    TabStrip(side: side, pane: pane).transition(.opacity)
                    Line()
                }
                if places {
                    PlacesStrip(side: side, pane: pane).transition(.opacity)
                }
                if !pane.filter.isEmpty {
                    // Over the names, where they stand in the middle.
                    FilterStrip(side: side, pane: pane)
                        .frame(maxWidth: zen && pane.viewMode == .list ? FileTable.bareWidth : .infinity)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                    Line()
                }
                PaneContent(side: side, pane: pane)
                    .overlay { PaneNotes(side: side, pane: pane) }
            }
            .animation(Motion.move, value: tabs)
            .animation(Motion.move, value: places)
            .animation(Motion.move, value: pane.filter.isEmpty)
            .clipped()
            if foot { PaneFoot(pane: pane).transition(.opacity) }
        }
        .animation(Motion.move, value: foot)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(side.name) pane, \(pane.display)")
    }
}

/// The list, the columns or the icons, as the pane is set to show.
struct PaneContent: View {
    let side: Side
    let pane: PaneSnapshot
    @Environment(AppStore.self) private var store

    var body: some View {
        let general = store.snapshot.settings.general
        let facets = Places(store.snapshot).facets(of: pane)
        ZStack {
            switch pane.viewMode {
            case .list:
                FileTable(side: side, pane: pane, general: general, facets: facets, bare: store.window.zen).transition(.opacity)
            case .columns:
                ColumnBrowser(side: side, pane: pane, general: general, facets: facets).transition(.opacity)
            case .grid:
                FileGrid(side: side, pane: pane, general: general, facets: facets).transition(.opacity)
            }
        }
        .animation(Motion.fade, value: pane.viewMode)
    }
}

// ----- the bar --------------------------------------------------------------

/// Where the pane is, and what can be done about it.
struct PaneBar: View {
    let side: Side
    let pane: PaneSnapshot
    let room: CGFloat
    @Environment(AppStore.self) private var store
    @State private var over = false

    var body: some View {
        let zen = store.window.zen
        Bar(room: room) {
            SidebarButton(side: side)
            if !zen { LocationButton(side: side, pane: pane).transition(.opacity) }
            Crumbs(side: side, pane: pane, active: store.snapshot.active == side)
                .padding(.leading, zen && room == 0 ? Island.Row.text - Island.Button.edge : 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            if pane.loading {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: Island.Button.width, height: Island.Button.height)
                    .transition(.opacity)
                    .accessibilityLabel("Loading")
            }
            if zen {
                IconButton("Leave zen mode", ShellKeys.zenSymbol, key: store.freeKey(ShellKeys.zen)) { store.toggleZen() }
                    .opacity(over ? 1 : 0)
                    .animation(Motion.shade, value: over)
                    .transition(.opacity)
            } else {
                if pane.caps.elevation {
                    SudoButton(side: side, elevated: pane.elevated).transition(.opacity)
                }
                ViewButton(side: side, mode: pane.viewMode).transition(.opacity)
            }
            JobsButton(side: side)
        }
        .onHover { over = $0 }
        .animation(Motion.fade, value: pane.loading)
    }
}

/// Hides and shows the places: the first button of the first bar.
struct SidebarButton: View {
    let side: Side
    @Environment(AppStore.self) private var store
    @Environment(\.sidebarFits) private var fits

    var body: some View {
        if side == .left, fits, !store.window.zen {
            IconButton(store.window.sidebar ? "Hide the sidebar" : "Show the sidebar", "sidebar.left",
                       key: store.freeKey(ShellKeys.sidebar)) { store.window.toggleSidebar() }
        }
    }
}

/// The jobs, at the end of the last bar; how many run stands in it.
struct JobsButton: View {
    let side: Side
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        if side == .right, !store.window.zen {
            let running = store.snapshot.running
            IconButton(store.snapshot.jobsOpen ? "Hide the jobs" : "Show the jobs", "tray",
                       key: store.keys.label("toggle-jobs"), isOn: store.snapshot.jobsOpen) { store.command(.toggleJobs) }
                .overlay(alignment: .topTrailing) {
                    Circle().fill(theme.color(\.accent)).frame(width: 5, height: 5)
                        .padding(4)
                        .opacity(running > 0 ? 1 : 0)
                        .animation(Motion.fade, value: running > 0)
                        .allowsHitTesting(false)
                }
                .accessibilityValue(running > 0 ? "\(running) running" : "")
        }
    }
}

private struct SudoButton: View {
    let side: Side
    let elevated: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        Button(elevated ? "Drop root privileges" : "Work as root", systemImage: elevated ? "lock.open" : "lock") {
            store.command(.toggleSudo, on: side)
        }
        .buttonStyle(.island(isOn: elevated))
        .focusable(false)
        .help((elevated ? "Drop root privileges" : "Work as root") + (store.keys.label("toggle-sudo").map { " (\($0))" } ?? ""))
    }
}

/// How the pane shows its folder: list, columns or icons.
private struct ViewButton: View {
    let side: Side
    let mode: ViewMode
    @Environment(AppStore.self) private var store
    @State private var anchor = MenuAnchor()

    var body: some View {
        IconButton("View as", mode.symbol) {
            let menu = NSMenu(title: "View")
            menu.autoenablesItems = false
            for mode in ViewMode.all {
                let item = ActionMenuItem(mode.title, symbol: mode.symbol) { store.pane(side, .viewAs(mode: mode)) }
                KeyMap.apply(store.keys.binding(for: .viewAs(mode: mode)), to: item)
                item.state = mode == self.mode ? .on : .off
                menu.addItem(item)
            }
            anchor.pop(menu)
        }
        .background(MenuAnchorView(anchor: anchor))
        .accessibilityValue(mode.title)
    }
}

/// The path, a word to press for every folder of it. What doesn't fit is
/// behind "…"; the folder itself is the bar's name.
struct Crumbs: View {
    let side: Side
    let pane: PaneSnapshot
    let active: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    private var all: [Crumb] {
        let root = Crumb(name: pane.kind == .local ? "/" : pane.locationLabel, path: Data("/".utf8))
        return [root] + pane.crumbs
    }

    var body: some View {
        let all = all
        // From the whole path to the folder's name alone.
        ViewThatFits(in: .horizontal) {
            ForEach(0..<all.count, id: \.self) { hidden in
                line(all, hidden: hidden)
            }
            name(all[all.count - 1])
        }
        .frame(height: Island.Button.height)
        // The names fade by their own time, and would go to a new place by
        // it too, apart from the arrows.
        .geometryGroup()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Path")
    }

    private func line(_ all: [Crumb], hidden: Int) -> some View {
        HStack(spacing: 0) {
            if hidden > 0 {
                Menu {
                    ForEach(Array(all.prefix(hidden).enumerated().reversed()), id: \.offset) { _, crumb in
                        Button(crumb.name, systemImage: "folder") { go(crumb) }
                    }
                } label: {
                    Text("…").foregroundStyle(theme.color(\.dim)).padding(.horizontal, 2)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Folders above")
                arrow
            }
            ForEach(Array(all.enumerated().dropFirst(hidden)), id: \.offset) { ix, crumb in
                if ix == all.count - 1 {
                    name(crumb).fixedSize()
                } else {
                    CrumbButton(name: crumb.name) { go(crumb) }
                    arrow
                }
            }
        }
    }

    private var arrow: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: Island.Icon.small - 2, weight: .semibold))
            .foregroundStyle(theme.color(\.faint))
            .padding(.horizontal, 3)
            .accessibilityHidden(true)
    }

    private func name(_ crumb: Crumb) -> some View {
        Text(crumb.name)
            .islandText(.rowStrong)
            .foregroundStyle(theme.color(pane.elevated ? \.error : active ? \.text : \.dim))
            .lineLimit(1)
            .truncationMode(.middle)
            .animation(Motion.fade, value: active)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
    }

    private func go(_ crumb: Crumb) { store.pane(side, .navigate(path: crumb.path)) }
}

private struct CrumbButton: View {
    let name: String
    let action: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        Button(action: action) {
            Text(name)
                .islandText(.row)
                .foregroundStyle(theme.color(over ? \.text : \.dim))
                .fixedSize()
                .frame(height: Island.Button.height)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { over = $0 }
        .animation(Motion.shade, value: over)
        .accessibilityLabel("Go to \(name)")
    }
}

// ----- strips ---------------------------------------------------------------

/// The pane's tabs, shown when there are two or more.
struct TabStrip: View {
    let side: Side
    let pane: PaneSnapshot
    @Namespace private var shade
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack(spacing: Island.Tab.gap) {
            ForEach(Array(pane.tabTitles.enumerated()), id: \.offset) { ix, title in
                PaneTab(title: title, picked: ix == Int(pane.activeTab), shade: shade,
                        pick: { store.pane(side, .selectTab(index: UInt32(ix))) },
                        close: { store.pane(side, .closeTab(index: UInt32(ix))) })
                    .frame(maxWidth: Island.Tab.width - Island.Tab.gap)
                    .transition(.opacity)
            }
        }
        .animation(Motion.move, value: pane.activeTab)
        .animation(Motion.move, value: pane.tabTitles.count)
        .padding(.horizontal, Island.Tab.inset)
        .padding(.top, Island.Tab.top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Island.Tab.strip - Island.Stroke.line, alignment: .top)
    }
}

private struct PaneTab: View {
    let title: String
    let picked: Bool
    let shade: Namespace.ID
    let pick, close: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Island.Radius.control, style: .continuous)
        Button(action: pick) {
            Text(title)
                .islandText(.small)
                .foregroundStyle(theme.color(picked ? \.text : \.dim))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
                .frame(height: Island.Button.height)
                .background {
                    if picked {
                        shape.fill(theme.color(\.row)).matchedGeometryEffect(id: "tab", in: shade)
                    } else {
                        shape.fill(theme.color(\.rowHover)).opacity(over ? 1 : 0)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .overlay(alignment: .leading) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: Island.Icon.small, weight: .semibold))
                    .foregroundStyle(theme.color(\.dim))
                    .frame(width: Island.Tab.close, height: Island.Tab.close)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .padding(.leading, 4)
            .opacity(over ? 1 : 0)
            .accessibilityLabel("Close \(title)")
        }
        .onHover { over = $0 }
        .animation(Motion.shade, value: over)
    }
}

/// The folders saved for this pane's host, and the button that saves this one.
struct PlacesStrip: View {
    let side: Side
    let pane: PaneSnapshot
    @Namespace private var shade
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(pane.places.enumerated()), id: \.element.id) { ix, place in
                        PlacePill(name: place.name, picked: place.current, shade: shade) {
                            store.pane(side, .navigate(path: place.path))
                        }
                        .help(help(ix, place))
                        .contextMenu { menu(ix, place) }
                        .transition(.opacity)
                    }
                }
                .animation(Motion.move, value: pane.places)
                .padding(.leading, Island.Button.edge)
            }
            let saved = pane.placeSaved
            IconButton(saved ? "Forget this folder" : "Save this folder", saved ? "bookmark.slash" : "bookmark",
                       key: store.keys.label("toggle-place")) { store.command(.togglePlace, on: side) }
                .disabled(pane.kind == .archive)
                .padding(.trailing, Island.Button.edge)
        }
        .frame(height: Island.Base.strip)
    }

    private func help(_ ix: Int, _ place: PlaceItem) -> String {
        let key = ix < 9 ? store.keys.label("go-to-place-\(ix + 1)") : nil
        return key.map { "\(place.display) (\($0))" } ?? place.display
    }

    @ViewBuilder
    private func menu(_ ix: Int, _ place: PlaceItem) -> some View {
        Button("Rename…", systemImage: "pencil") { store.pane(side, .renamePlace(id: place.id)) }
        Button("Move Left", systemImage: "chevron.left") { store.pane(side, .movePlace(id: place.id, delta: -1)) }
            .disabled(ix == 0)
        Button("Move Right", systemImage: "chevron.right") { store.pane(side, .movePlace(id: place.id, delta: 1)) }
            .disabled(ix == pane.places.count - 1)
        Divider()
        Button("Remove", systemImage: "bookmark.slash") { store.pane(side, .removePlace(id: place.id)) }
    }
}

private struct PlacePill: View {
    let name: String
    let picked: Bool
    let shade: Namespace.ID
    let open: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Island.Radius.control, style: .continuous)
        Button(action: open) {
            PillTitle(title: name, isOn: picked)
                .foregroundStyle(theme.color(picked ? \.text : \.dim))
                .padding(.horizontal, 9)
                .frame(height: Island.Base.pill)
                .background {
                    if picked {
                        shape.fill(theme.color(\.row)).matchedGeometryEffect(id: "place", in: shade)
                    } else {
                        shape.fill(theme.color(\.rowHover)).opacity(over ? 1 : 0)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { over = $0 }
        .animation(Motion.shade, value: over)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// What was typed into the list, and how much of the folder it leaves.
struct FilterStrip: View {
    let side: Side
    let pane: PaneSnapshot
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: Island.Button.step - Island.Button.width) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: Island.Icon.row))
                    .foregroundStyle(theme.color(\.dim))
                Text(pane.filter).islandText(.row).foregroundStyle(theme.color(\.text)).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 4)
                Text("\(pane.shown) of \(pane.unfiltered)")
                    .font(Island.Text.number.font)
                    .foregroundStyle(theme.color(\.dim))
                    .fixedSize()
            }
            .padding(.horizontal, Island.Base.cell)
            .frame(height: Island.Button.height)
            .background(theme.color(\.row), in: .rect(cornerRadius: Island.Radius.control, style: .continuous))
            .frame(maxWidth: Island.Find.fieldMax)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Filter \(pane.filter), \(pane.shown) of \(pane.unfiltered)")
            IconButton("Show everything", "xmark", key: "esc") { store.command(.clearFilter, on: side) }
            Spacer(minLength: 0)
        }
        .padding(.leading, Island.Find.inset)
        .padding(.trailing, Island.Button.edge)
        .frame(height: Island.Find.bar - Island.Stroke.line)
    }
}

/// How much is here and marked, and what is free.
private struct PaneFoot: View {
    let pane: PaneSnapshot
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Text(pane.status).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            if let free = pane.free { Text(free).fixedSize() }
        }
        .font(Island.Text.caption.font.monospacedDigit())
        .foregroundStyle(theme.color(\.dim))
        .padding(.horizontal, Island.Row.text)
        .frame(height: Island.Base.head)
        .accessibilityElement(children: .combine)
    }
}

// ----- instead of the files --------------------------------------------------

/// What is said in the place of the files: an error, that nothing matches
/// or is there, and a connection that was closed.
struct PaneNotes: View {
    let side: Side
    let pane: PaneSnapshot
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        ZStack {
            if pane.disconnected {
                theme.color(\.host).opacity(0.9)
                VStack(spacing: 14) {
                    Text("Connection closed").islandText(.row).foregroundStyle(theme.color(\.dim))
                    Button("Reconnect") { store.pane(side, .reconnect) }.buttonStyle(.filled)
                }
            } else if let error = pane.error, pane.rowCount <= 1 {
                EmptyNote(text: error, isError: true) {
                    Button("Retry") { store.pane(side, .retry) }.buttonStyle(.words)
                }
            } else if !pane.filter.isEmpty, pane.shown == 0 {
                EmptyNote("Nothing here matches “\(pane.filter)”")
            } else if isEmpty {
                EmptyNote("Empty folder").allowsHitTesting(false)
            }
        }
        .animation(Motion.fade, value: pane.disconnected)
    }

    private var isEmpty: Bool {
        guard !pane.loading, pane.error == nil, pane.filter.isEmpty, pane.viewMode != .columns else { return false }
        return pane.rowCount == 0
            || pane.rowCount == 1 && store.core.rows(side: side, start: 0, count: 1).first?.isParent == true
    }
}
