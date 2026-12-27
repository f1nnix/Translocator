import AppKit
import Islands
import SwiftUI

extension BookmarkField: Identifiable {
    public var id: String { key }
}

extension BookmarkRow: Identifiable {}

/// The bookmark editor (`DialogKindSnapshot.bookmarkEdit`), as the GPUI
/// shell's `render_edit` in `crates/translocator/src/bookmarks.rs`.
///
/// Generic, like the core: the type picker (new bookmarks only), the name,
/// then whatever fields the selected plugin declares, the advanced ones
/// behind a disclosure. Validation, summaries and saving are the core's; the
/// card only asks the system for a local path ("Choose"). Every edit goes
/// out as `Input.bookmarks(input:)` at once, and the card closes when the
/// core drops the dialog.
struct BookmarkEditDialog: View {
    let id: UInt64
    let dialog: BookmarkEditSnapshot
    @Environment(AppStore.self) private var store
    /// What was typed, by `plugin/key` ("name" for the name), shown until
    /// the core's echo catches up so a fast typist's text is never reset.
    @State private var typed: [String: String] = [:]
    @State private var revealed: Set<String> = []
    @FocusState private var focus: String?

    @Environment(\.island) private var theme

    var body: some View {
        FormCard(title: dialog.title, width: 560, cancel: cancel) {
            if dialog.isNew && dialog.plugins.count > 1 {
                ViewThatFits(in: .horizontal) {
                    Pills(items: dialog.plugins.map { .init(value: $0.id, title: $0.name) }, chosen: dialog.plugin) {
                        send(.plugin(dialog: id, plugin: $0))
                    }
                    .padding(.leading, -9)
                    typePicker.pickerStyle(.menu).labelsHidden().fixedSize()
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Connection type")
            }
            if !dialog.description.isEmpty {
                Text(dialog.description)
                    .islandText(.small)
                    .foregroundStyle(theme.color(\.dim))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                line("Name") {
                    TextField("Name", text: text("name", dialog.name) { send(.name(dialog: id, text: $0)) },
                              prompt: prompt(dialog.namePlaceholder))
                        .focused($focus, equals: "name")
                        .islandField()
                }
                ForEach(dialog.fields) { field in row(field).transition(.opacity) }
            }
            .animation(Motion.move, value: dialog.fields.map(\.key))
            if dialog.hasAdvanced {
                Button {
                    send(.toggleAdvanced(dialog: id))
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: Island.Icon.small, weight: .semibold))
                            .rotationEffect(.degrees(dialog.advanced ? 90 : 0))
                            .animation(Motion.move, value: dialog.advanced)
                        Text(dialog.advancedLabel)
                    }
                }
                .buttonStyle(.words)
                .padding(.leading, -Island.Row.inset)
                .accessibilityValue(dialog.advanced ? "shown" : "hidden")
            }
            if let error = dialog.error {
                Text(error)
                    .islandText(.small)
                    .foregroundStyle(theme.color(\.error))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Error: \(error)")
            }
        } foot: {
            if dialog.saving {
                ProgressView().controlSize(.small).accessibilityLabel("Checking the bookmark")
            }
            Spacer(minLength: 0)
            Button("Cancel", action: cancel).buttonStyle(.words)
            Button("Save") { send(.save(dialog: id, open: false)) }.buttonStyle(.words).disabled(dialog.saving)
            Button("Save and Open") { send(.save(dialog: id, open: true)) }.buttonStyle(.filled).disabled(dialog.saving)
        }
        .islandText(.row)
        .foregroundStyle(theme.color(\.text))
        .onAppear { focus = dialog.autofocus ?? "name" }
        .onCardKey { key in
            switch key {
            case .enter: if !dialog.saving { send(.save(dialog: id, open: true)) }
            case .escape: cancel()
            default: return key == .beside
            }
            return true
        }
    }

    private func cancel() { store.dialog(id, .cancel) }

    private var typePicker: some View {
        Picker("Type", selection: Binding(
            get: { dialog.plugin },
            set: { send(.plugin(dialog: id, plugin: $0)) }
        )) {
            ForEach(dialog.plugins, id: \.id) { plugin in
                Text(plugin.name).tag(plugin.id)
            }
        }
    }

    // ----- one field ----------------------------------------------------------

    private func line<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .islandText(.small)
                .foregroundStyle(theme.color(\.dim))
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 120, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) { control() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func prompt(_ text: String) -> Text? {
        text.isEmpty ? nil : Text(text).foregroundStyle(theme.color(\.faint))
    }

    private func row(_ field: BookmarkField) -> some View {
        line(field.label) {
            control(field)
            if !field.help.isEmpty {
                Text(field.help)
                    .islandText(.small)
                    .foregroundStyle(theme.color(\.dim))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .id("\(dialog.plugin)/\(field.key)")
    }

    @ViewBuilder
    private func control(_ field: BookmarkField) -> some View {
        let key = field.key
        let value = text("\(dialog.plugin)/\(key)", field.value) { send(.field(dialog: id, key: key, value: $0)) }
        let prompt = prompt(field.placeholder)
        switch field.kind {
        case .toggle:
            Toggle(field.label, isOn: Binding(
                get: { field.on },
                set: { send(.toggle(dialog: id, key: key, on: $0)) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        case .choice:
            Picker(field.label, selection: Binding(
                get: { field.value },
                set: { send(.field(dialog: id, key: key, value: $0)) }
            )) {
                ForEach(field.choices, id: \.value) { choice in
                    Text(choice.label).tag(choice.value)
                }
            }
            .labelsHidden()
            .fixedSize()
        case .secret:
            HStack(spacing: 2) {
                Group {
                    if revealed.contains(key) {
                        TextField(field.label, text: value, prompt: prompt)
                    } else {
                        SecureField(field.label, text: value, prompt: prompt)
                    }
                }
                .focused($focus, equals: key)
                .islandField()
                IconButton(revealed.contains(key) ? "Hide \(field.label)" : "Show \(field.label)",
                           revealed.contains(key) ? "eye.slash" : "eye") {
                    if revealed.contains(key) { revealed.remove(key) } else { revealed.insert(key) }
                }
            }
        case .localPath:
            HStack(spacing: 2) {
                TextField(field.label, text: value, prompt: prompt)
                    .focused($focus, equals: key)
                    .islandField()
                Button("Choose") { choose(field) }
                    .buttonStyle(.words)
                    .accessibilityLabel("Choose \(field.label)")
            }
        case .number:
            TextField(field.label, text: value, prompt: prompt)
                .monospacedDigit()
                .focused($focus, equals: key)
                .islandField()
                .frame(maxWidth: 120)
        case .text:
            TextField(field.label, text: value, prompt: prompt)
                .focused($focus, equals: key)
                .islandField()
        }
    }

    /// A text binding: what was typed here, else the core's value.
    private func text(_ slot: String, _ current: String, _ send: @escaping (String) -> Void) -> Binding<String> {
        Binding(
            get: { typed[slot] ?? current },
            set: { new in
                typed[slot] = new
                send(new)
            }
        )
    }

    private func send(_ input: BookmarksInput) {
        store.send(.bookmarks(input: input))
    }

    /// "Choose…": the system's file (or folder) picker; its answer goes to
    /// the core, which fills the field in.
    private func choose(_ field: BookmarkField) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !dialog.picksDirectories
        panel.canChooseDirectories = dialog.picksDirectories
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.message = field.label
        let current = (typed["\(dialog.plugin)/\(field.key)"] ?? field.value) as NSString
        if current.length > 0 {
            let url = URL(fileURLWithPath: current.expandingTildeInPath)
            panel.directoryURL = dialog.picksDirectories ? url : url.deletingLastPathComponent()
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let bytes = url.withUnsafeFileSystemRepresentation { pointer in
            pointer.map { Data(bytes: $0, count: strlen($0)) } ?? Data(url.path.utf8)
        }
        typed["\(dialog.plugin)/\(field.key)"] = nil
        send(.pathChosen(dialog: id, key: field.key, path: bytes))
    }
}

/// The bookmark manager (`DialogKindSnapshot.bookmarks`): every bookmark
/// with its summary and whether it is connected; what can be done with one
/// is under the pointer and in its context menu.
struct BookmarksManagerDialog: View {
    let id: UInt64
    let dialog: BookmarksManagerSnapshot
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme
    @State private var picked: String?

    var body: some View {
        FormCard(title: dialog.title, width: 560, height: 480, cancel: cancel) {
            if dialog.rows.isEmpty {
                EmptyNote(dialog.emptyText).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(dialog.rows) { row in
                                BookmarkManagerRow(manager: id, row: row, picked: row.id == current) { picked = row.id }
                            }
                        }
                        .animation(Motion.move, value: dialog.rows.map(\.id))
                    }
                    .onChange(of: picked) { if let picked { scroll.scrollTo(picked) } }
                }
                .padding(.horizontal, Island.Row.inset - 20)
                .padding(.vertical, Island.Row.inset - 20)
            }
        } foot: {
            Button("New bookmark") { send(.new(manager: id)) }
                .buttonStyle(.words)
                .padding(.leading, -Island.Row.inset)
            Spacer(minLength: 0)
            if let row = dialog.rows.first(where: { $0.id == current }) {
                Button(row.openLabel) { send(.open(manager: id, id: row.id)) }.buttonStyle(.filled)
            }
        }
        .onCardKey { key in
            let rows = dialog.rows
            let at = rows.firstIndex { $0.id == current }
            switch key {
            case .up: if let at, at > 0 { picked = rows[at - 1].id }
            case .down: if let at, at + 1 < rows.count { picked = rows[at + 1].id }
            case .enter: if let current { send(.open(manager: id, id: current)) }
            case .escape, .beside: cancel()
            }
            return true
        }
    }

    /// The first is chosen until another is.
    private var current: String? {
        dialog.rows.contains { $0.id == picked } ? picked : dialog.rows.first?.id
    }

    private func cancel() { store.dialog(id, .cancel) }

    private func send(_ input: BookmarksInput) {
        store.send(.bookmarks(input: input))
    }
}

private struct BookmarkManagerRow: View {
    let manager: UInt64
    let row: BookmarkRow
    let picked: Bool
    let pick: () -> Void
    @State private var over = false
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: row.icon == .local ? "folder" : "server.rack")
                .font(.system(size: Island.Icon.card))
                .foregroundStyle(theme.color(row.connected ? \.accent : \.dim))
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name).islandText(.rowStrong).foregroundStyle(theme.color(\.text))
                Text(row.connected ? "connected" + (row.summary.isEmpty ? "" : "  \(row.summary)") : row.summary)
                    .islandText(.small)
                    .foregroundStyle(theme.color(\.dim))
                    .truncationMode(.middle)
            }
            .lineLimit(1)
            .padding(.leading, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            HStack(spacing: 2) {
                IconButton("Move \(row.name) up", "arrow.up") { send(.move(id: row.id, delta: -1)) }.disabled(!row.canMoveUp)
                IconButton("Move \(row.name) down", "arrow.down") { send(.move(id: row.id, delta: 1)) }.disabled(!row.canMoveDown)
                IconButton("Edit \(row.name)", "pencil") { send(.edit(manager: manager, id: row.id)) }
                IconButton("Delete \(row.name)", "trash") { send(.delete(id: row.id)) }
            }
            .opacity(over || picked ? 1 : 0)
            .animation(Motion.shade, value: over || picked)
        }
        .padding(.leading, Island.Row.inset)
        .padding(.trailing, Island.Row.count)
        .frame(height: Island.Row.tall)
        .islandRow(picked: picked)
        .onHover { over = $0 }
        .onTapGesture(count: 2) { send(.open(manager: manager, id: row.id)) }
        .simultaneousGesture(TapGesture().onEnded(pick))
        .contextMenu {
            Button(row.openLabel) { send(.open(manager: manager, id: row.id)) }
            Button("Edit…") { send(.edit(manager: manager, id: row.id)) }
            Divider()
            Button("Move Up") { send(.move(id: row.id, delta: -1)) }.disabled(!row.canMoveUp)
            Button("Move Down") { send(.move(id: row.id, delta: 1)) }.disabled(!row.canMoveDown)
            Divider()
            Button("Delete…", role: .destructive) { send(.delete(id: row.id)) }
        }
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func send(_ input: BookmarksInput) {
        store.send(.bookmarks(input: input))
    }
}
