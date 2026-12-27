import AppKit
import Islands
import SwiftUI

/// The palette (⌘P): every place and every command, found by a few letters.
struct PaletteView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.windowSize) private var size
    @Environment(\.island) private var theme
    @State private var query = ""
    @State private var picked = 0
    @State private var all: [PaletteItem] = []

    var body: some View {
        let hits = PaletteItem.find(query, in: all)
        FloatingCard {
            HStack(spacing: 0) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: Island.Icon.field))
                    .foregroundStyle(theme.color(\.dim))
                    .frame(width: 24)
                    .padding(.leading, 12)
                    .padding(.trailing, Island.Palette.text - 36)
                CardField(text: $query, placeholder: "Go to a place or do something")
                    .padding(.trailing, Island.Row.text)
            }
            .frame(height: Island.Palette.head)
            Line()
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(hits.enumerated()), id: \.element.item.id) { ix, hit in
                            CardRow(title: hit.item.title, match: hit.match, detail: hit.item.detail, key: hit.item.key,
                                    icon: hit.item.icon, facet: hit.item.facet, picked: ix == picked) { run(hit.item) }
                        }
                    }
                    .padding(.vertical, Island.Palette.inset)
                }
                .scrollIndicators(.never)
                .frame(height: min(CGFloat(hits.count) * Island.Palette.row + 2 * Island.Palette.inset,
                                   FloatingCard<EmptyView>.room(size, rest: Island.Palette.head)))
                .onChange(of: picked) { if hits.indices.contains(picked) { scroll.scrollTo(hits[picked].item.id) } }
                .onChange(of: query) {
                    picked = 0
                    if let first = hits.first { scroll.scrollTo(first.item.id, anchor: .bottom) }
                }
            }
            .overlay {
                if hits.isEmpty { Text("Nothing found").islandText(.row).foregroundStyle(theme.color(\.dim)) }
            }
            .frame(minHeight: 60)
        }
        .onAppear { all = PaletteItem.all(store) }
        .onCardKey { key in
            switch key {
            case .up: if !hits.isEmpty { picked = (picked + hits.count - 1) % hits.count }
            case .down: if !hits.isEmpty { picked = (picked + 1) % hits.count }
            case .enter: if hits.indices.contains(picked) { run(hits[picked].item) }
            case .escape, .beside: store.window.palette = false
            }
            return true
        }
    }

    /// First the palette goes and the keyboard is back where it was.
    private func run(_ item: PaletteItem) {
        store.window.palette = false
        DispatchQueue.main.async { MainActor.assumeIsolated(item.run) }
    }
}

struct PaletteItem: Identifiable {
    let id, title: String
    var detail: String?
    var key: String?
    let icon: String
    var facet: Island.Facet?
    let run: @MainActor () -> Void

    @MainActor
    static func all(_ store: AppStore) -> [PaletteItem] {
        let snapshot = store.snapshot
        let side = snapshot.active
        let places = Places(snapshot)
        var out: [PaletteItem] = []
        for (ix, place) in store.pane(side).places.enumerated() {
            out.append(PaletteItem(id: "saved/\(place.id)", title: place.name, detail: place.display,
                                   key: ix < 9 ? store.keys.label("go-to-place-\(ix + 1)") : nil, icon: "bookmark") {
                store.pane(side, .navigate(path: place.path))
            })
        }
        for (ix, folder) in places.folders.enumerated() {
            out.append(PaletteItem(id: "folder/\(ix)", title: folder.label, detail: folder.display, icon: folder.icon.symbol,
                                   facet: places.facet(.folder(ix))) { store.pane(side, .openLocal(path: folder.path)) })
        }
        for bookmark in places.bookmarks {
            out.append(PaletteItem(id: "bookmark/\(bookmark.id)", title: bookmark.name, detail: bookmark.summary, icon: bookmark.symbol,
                                   facet: places.facet(.bookmark(bookmark.id))) { store.pane(side, .openBookmark(id: bookmark.id)) })
        }
        for command in store.keys.commands {
            guard case .command(let action) = command.target, !hidden(command) else { continue }
            out.append(PaletteItem(id: command.id, title: command.label, key: command.bindings.first?.pretty, icon: command.symbol) {
                store.command(action)
            })
        }
        out.append(PaletteItem(id: "sidebar", title: store.window.sidebar ? "Hide the sidebar" : "Show the sidebar",
                               key: store.freeKey(ShellKeys.sidebar), icon: "sidebar.left") { store.window.toggleSidebar() })
        out.append(PaletteItem(id: "zen", title: store.window.zen ? "Leave zen mode" : "Zen mode",
                               key: store.freeKey(ShellKeys.zen), icon: ShellKeys.zenSymbol) { store.toggleZen() })
        let dark = Theme.shared.isDark
        out.append(PaletteItem(id: "look", title: dark ? "Light look" : "Dark look", icon: dark ? "sun.max" : "moon") {
            store.send(.settings(edit: .appearanceMode(mode: dark ? .light : .dark)))
        })
        for page in SettingsPage.allCases {
            out.append(PaletteItem(id: "settings/\(page)", title: "Settings: \(page.title)", icon: page.symbol) { store.window.settings = page })
        }
        for choice in ThemeChoices.all {
            out.append(PaletteItem(id: "theme/\(choice.id)", title: "Theme: \(choice.theme.name)", icon: "paintpalette") { choice.use(store) })
        }
        out.append(PaletteItem(id: "help", title: "Help", icon: "questionmark.circle") { store.command(.openHelp) })
        out.append(PaletteItem(id: "about", title: "About Translocator", icon: "info.circle") { store.command(.about) })
        return out
    }

    /// Of use only as a key.
    private static func hidden(_ command: KeyCommand) -> Bool {
        ["cursor-", "page-", "go-to-place-"].contains { command.id.hasPrefix($0) }
            || ["mark-up", "mark-down", "filter-backspace", "focus-pane"].contains(command.id)
    }

    // ----- finding ------------------------------------------------------------

    struct Hit {
        let item: PaletteItem
        let match: [Range<String.Index>]
        let rank: Int
    }

    /// Every word typed begins a word of the name, or is in it, or in what
    /// stands beside it; the nearest to the beginning first.
    static func find(_ query: String, in items: [PaletteItem]) -> [Hit] {
        let words = query.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return items.map { Hit(item: $0, match: [], rank: 0) } }
        let hits = items.compactMap { item -> Hit? in
            var rank = 0
            var match: [Range<String.Index>] = []
            for word in words {
                let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
                if let start = item.title.range(of: word, options: options.union(.anchored)) {
                    match.append(start)
                } else if let start = item.title.range(of: " " + word, options: options) {
                    match.append(item.title.index(after: start.lowerBound)..<start.upperBound)
                    rank += 1
                } else if let inside = item.title.range(of: word, options: options) {
                    match.append(inside)
                    rank += 2
                } else if item.detail?.range(of: word, options: options) != nil {
                    rank += 3
                } else {
                    return nil
                }
            }
            return Hit(item: item, match: match, rank: rank)
        }
        return hits.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element)
    }
}

extension KeyCommand {
    /// The same in the palette and wherever else the command has an icon.
    var symbol: String {
        switch id {
        case "toggle-mark", "mark-all", "mark-by-mask": "checkmark.circle"
        case "unmark-all", "unmark-by-mask": "circle"
        case "invert-marks": "circle.lefthalf.filled"
        case "open": "arrow.right"
        case "go-parent": "arrow.up"
        case "go-back": "chevron.left"
        case "go-forward": "chevron.right"
        case "go-home": "house"
        case "go-to-path": "arrow.turn.down.right"
        case "refresh": "arrow.clockwise"
        case "toggle-hidden": "eye"
        case "locations", "locations-left", "locations-right": "internaldrive"
        case "new-tab": "plus.square.on.square"
        case "close-tab": "xmark"
        case "next-tab": "arrow.right.square"
        case "prev-tab": "arrow.left.square"
        case "switch-pane": "rectangle.split.2x1"
        case "swap-panes": "arrow.left.arrow.right"
        case "mirror-pane": "equal"
        case "view-as-list": ViewMode.list.symbol
        case "view-as-columns": ViewMode.columns.symbol
        case "view-as-icons": ViewMode.grid.symbol
        case "quick-look", "view-file": "eye"
        case "toggle-place", "bookmark-connection", "manage-bookmarks": "bookmark"
        case "edit-file": "square.and.pencil"
        case "new-file": "doc.badge.plus"
        case "copy-files", "clipboard-copy": "doc.on.doc"
        case "move-files": "arrow.right.doc.on.clipboard"
        case "rename-file", "multi-rename": "pencil"
        case "new-folder": "folder.badge.plus"
        case "trash-files", "delete-files": "trash"
        case "properties": "info.circle"
        case "calc-size": "sum"
        case "copy-path": "link"
        case "clipboard-cut": "scissors"
        case "clipboard-paste": "doc.on.clipboard"
        case "open-externally": "arrow.up.forward.app"
        case "reveal-in-finder": "magnifyingglass"
        case "open-terminal", "focus-command-line": "terminal"
        case "find-files": "magnifyingglass"
        case "compare-dirs": "square.split.2x1"
        case "sync-dirs": "arrow.triangle.2.circlepath"
        case "open-archive", "pack-files", "extract-archive", "compress", "decompress": "archivebox"
        case "toggle-sudo": "lock"
        case "new-bookmark": "plus"
        case "disconnect": "powerplug"
        case "toggle-jobs": "tray"
        case "toggle-console": "apple.terminal"
        case "open-settings": "gearshape"
        case "quit": "power"
        default: "command"
        }
    }
}

/// The field of a card, without a frame, in the palette's type. It takes the
/// keyboard when it comes, with a part of its text selected if asked.
struct CardField: NSViewRepresentable {
    @Binding var text: String
    var placeholder = ""
    var secret = false
    var select: Utf16Range?
    @Environment(\.island) private var theme

    func makeCoordinator() -> Delegate { Delegate(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = secret ? NSSecureTextField(string: text) : NSTextField(string: text)
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = Island.Text.field.native
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        let select = select
        let accent = theme.native(\.accent)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let window = field.window, window.makeFirstResponder(field), let editor = field.currentEditor() else { return }
                (editor as? NSTextView)?.insertionPointColor = accent
                let length = (field.stringValue as NSString).length
                if let select {
                    let start = min(Int(select.start), length)
                    editor.selectedRange = NSRange(location: start, length: min(Int(select.length), length - start))
                } else {
                    editor.selectAll(nil)
                }
            }
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        field.textColor = theme.native(\.text)
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: theme.native(\.faint), .font: Island.Text.field.native,
        ])
        if field.stringValue != text { field.stringValue = text }
    }

    @MainActor
    final class Delegate: NSObject, NSTextFieldDelegate {
        var parent: CardField

        init(_ parent: CardField) { self.parent = parent }

        func controlTextDidBeginEditing(_ note: Notification) {
            guard let editor = (note.object as? NSTextField)?.currentEditor() as? NSTextView else { return }
            editor.insertionPointColor = parent.theme.native(\.accent)
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            parent.text = field.stringValue
        }
    }
}
