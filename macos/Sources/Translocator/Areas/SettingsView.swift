import AppKit
import Islands
import SwiftUI

enum SettingsPage: CaseIterable, Hashable {
    case general, appearance, keys

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .keys: "Keys"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintpalette"
        case .keys: "keyboard"
        }
    }
}

/// The settings (⌘, through the core's `OpenSettings`), a sheet over the
/// main window.
///
/// There is no OK button: every control sends its `Input.settings(edit:)`
/// at once, and what is drawn is `Snapshot.settings` as the core last said.
/// Recording a key combination, and the note about a clash, are this
/// view's own state; how much moves is `Motion`'s.
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme
    /// Kept while the card goes.
    @State private var last = SettingsPage.general

    var body: some View {
        let page = store.window.settings ?? last
        SheetCard(height: Island.Window.sheetHeight) {
            HStack(spacing: 0) {
                Pills(items: SettingsPage.allCases.map { .init(value: $0, title: $0.title, icon: $0.symbol) }, chosen: page,
                      height: 28) { store.window.settings = $0 }
                Spacer(minLength: 0)
                IconButton("Close", "xmark", key: "esc", action: close)
            }
            .padding(Island.Base.card)
            Line()
            ZStack {
                switch page {
                case .general: GeneralPage().transition(.opacity)
                case .appearance: AppearancePage().transition(.opacity)
                case .keys: KeysPage().transition(.opacity)
                }
            }
            .animation(Motion.fade, value: page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
        }
        .islandText(.row)
        .foregroundStyle(theme.color(\.text))
        .onChange(of: page, initial: true) { last = page }
        .onCardKey { key in
            switch key {
            case .escape, .beside: close()
            default: return false
            }
            return true
        }
    }

    private func close() { store.window.settings = nil }
}

// ----- groups and lines -------------------------------------------------------

/// The lines of one kind, on a ground of their own, with their name over it.
private struct SettingsGroup<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    @Environment(\.island) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let title {
                Text(title).padding(.leading, 20).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { lines in
                    ForEach(Array(lines.enumerated()), id: \.element.id) { ix, line in
                        if ix > 0 { Line() }
                        line
                    }
                }
            }
            .padding(.horizontal, 20)
            .background(theme.color(\.fill), in: .rect(cornerRadius: Island.Radius.host, style: .continuous))
        }
    }
}

/// A name at the left, what changes it at the right, and maybe a sentence
/// that explains it.
private struct SettingsLine<Control: View>: View {
    let name: String
    var help = ""
    @ViewBuilder var control: Control
    @Environment(\.island) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(name)
                Spacer(minLength: 0)
                control
            }
            .frame(minHeight: 46)
            if !help.isEmpty {
                Text(help)
                    .islandText(.small)
                    .foregroundStyle(theme.color(\.dim))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 440, alignment: .leading)
                    .padding(.top, -6)
                    .padding(.bottom, 12)
            }
        }
    }
}

private struct SettingsSwitch: View {
    let name: String
    var help = ""
    let on: Bool
    let set: (Bool) -> Void

    var body: some View {
        SettingsLine(name: name, help: help) {
            Toggle(name, isOn: Binding(get: { on }, set: { set($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

private struct SettingsChoice<Value: Hashable>: View {
    let name: String
    var help = ""
    let choices: [(value: Value, title: String)]
    let chosen: Value
    let choose: (Value) -> Void

    var body: some View {
        SettingsLine(name: name, help: help) {
            Picker(name, selection: Binding(get: { chosen }, set: { choose($0) })) {
                ForEach(choices, id: \.value) { Text($0.title).tag($0.value) }
            }
            .labelsHidden()
            .fixedSize()
        }
    }
}

private struct SettingsNumber: View {
    let name: String
    let value: Float
    let range: ClosedRange<Float>
    let set: (Float) -> Void

    var body: some View {
        SettingsLine(name: name) {
            HStack(spacing: 6) {
                Text("\(Int(value))").font(Island.Text.number.font)
                Stepper(name, value: Binding(get: { value }, set: { set($0) }), in: range, step: 1).labelsHidden()
            }
            .accessibilityElement(children: .contain)
            .accessibilityValue("\(Int(value)) points")
        }
    }
}

/// The groups of a page, scrolled under its bar.
private struct SettingsForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { content }
                .padding(20)
        }
    }
}

// ----- General ---------------------------------------------------------------

private struct GeneralPage: View {
    @Environment(AppStore.self) private var store
    @State private var terminal: String?
    @FocusState private var terminalFocused: Bool
    private let ranges = settingsRanges()
    private let sorts = sortKeyChoices().map { (value: $0.key, title: $0.label) }
    private let dates = dateFormatChoices().map { (value: $0.format, title: $0.label) }

    var body: some View {
        let general = store.snapshot.settings.general
        SettingsForm {
            SettingsGroup {
                SettingsSwitch(name: "Reopen the last folders", on: general.restoreFolders) { send(.restoreFolders(on: $0)) }
                SettingsSwitch(name: "Ask before moving to Trash", help: "Deleting permanently always asks.", on: general.confirmTrash) {
                    send(.confirmTrash(on: $0))
                }
                SettingsLine(name: "Terminal", help: terminalHelp()) {
                    TextField("Terminal", text: Binding(get: { terminal ?? general.terminal }, set: { terminal = $0 }),
                              prompt: Text("Terminal.app"))
                        .focused($terminalFocused)
                        .onSubmit(commitTerminal)
                        .islandField()
                        .frame(width: 220)
                }
            }
            SettingsGroup(title: "File list") {
                SettingsSwitch(name: "Hidden files", on: general.showHidden) { send(.showHidden(on: $0)) }
                SettingsSwitch(name: "Folders first", on: general.foldersFirst) { send(.foldersFirst(on: $0)) }
                SettingsSwitch(name: "Icons", on: general.showIcons) { send(.showIcons(on: $0)) }
                SettingsChoice(name: "Sort new tabs by", choices: sorts, chosen: general.sort) { send(.sort(key: $0)) }
                SettingsSwitch(name: "Largest or newest first", on: general.sortDescending) { send(.sortDescending(on: $0)) }
                SettingsChoice(name: "Dates", choices: dates, chosen: general.dateFormat) { send(.dateFormat(format: $0)) }
                SettingsNumber(name: "Text size", value: general.fontSize, range: ranges.fontSizeMin...ranges.fontSizeMax) {
                    send(.fontSize(size: $0))
                }
                SettingsNumber(name: "Row height", value: general.rowHeight, range: ranges.rowHeightMin...ranges.rowHeightMax) {
                    send(.rowHeight(height: $0))
                }
            }
            Button("Restore defaults") {
                terminal = nil
                send(.resetGeneral)
            }
            .buttonStyle(.words)
            .padding(.leading, 20 - Island.Row.inset)
        }
        .onChange(of: terminalFocused) { _, focused in if !focused { commitTerminal() } }
        .onDisappear(perform: commitTerminal)
    }

    /// The terminal goes to the core when editing ends, not per keystroke.
    private func commitTerminal() {
        guard let text = terminal else { return }
        terminal = nil
        if text != store.snapshot.settings.general.terminal {
            send(.terminal(command: text))
        }
    }

    private func send(_ edit: SettingsEdit) {
        store.send(.settings(edit: edit))
    }
}

// ----- Appearance ------------------------------------------------------------

private struct AppearancePage: View {
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme
    private let modes = appearanceModeChoices().map { (value: $0.mode, title: $0.label) }

    var body: some View {
        let appearance = store.snapshot.settings.appearance
        let all = ThemeChoices.all
        let light = (all.first { $0.light == appearance.light } ?? all[0]).id
        let dark = (all.first { $0.dark == appearance.dark } ?? all[0]).id
        SettingsForm {
            SettingsGroup {
                SettingsChoice(name: "Look", choices: modes, chosen: appearance.mode) {
                    store.send(.settings(edit: .appearanceMode(mode: $0)))
                }
                SettingsChoice(name: "Animations", choices: Motion.Mode.allCases.map { ($0, $0.title) }, chosen: Motion.shared.mode) {
                    Motion.shared.mode = $0
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Theme").padding(.leading, 20).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [SwiftUI.GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                    ForEach(all) { choice in
                        Swatch(theme: choice.theme, picked: choice.id == (Theme.shared.isDark ? dark : light)) { choice.use(store) }
                    }
                }
                .padding(.vertical, 5)
            }
            SettingsGroup(title: "One for each look") {
                SettingsChoice(name: "Light", choices: all.map { ($0.id, $0.theme.name) }, chosen: light) { id in
                    guard let choice = all.first(where: { $0.id == id }) else { return }
                    store.send(.settings(edit: .lightTheme(name: choice.light)))
                }
                SettingsChoice(name: "Dark", choices: all.map { ($0.id, $0.theme.name) }, chosen: dark) { id in
                    guard let choice = all.first(where: { $0.id == id }) else { return }
                    store.send(.settings(edit: .darkTheme(name: choice.dark)))
                }
            }
        }
    }
}

/// A theme as a small window of its own.
private struct Swatch: View {
    let theme: Island.Theme
    let picked: Bool
    let use: () -> Void
    @Environment(\.island) private var current

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Island.Radius.block, style: .continuous)
        Button(action: use) {
            VStack(spacing: 5) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Aa")
                        .font(.system(size: Island.Text.field.size, weight: .semibold))
                        .foregroundStyle(theme.color(\.text))
                    if theme.light.facets != nil {
                        HStack(spacing: 2) {
                            ForEach(Island.Facet.allCases, id: \.self) { facet in
                                Capsule().fill(theme.color { $0[facet] })
                            }
                        }
                        .frame(width: 40, height: 4)
                    } else {
                        Capsule().fill(theme.color(\.accent)).frame(width: 26, height: 4)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(theme.color(\.host), in: .rect(cornerRadius: Island.Radius.key, style: .continuous))
                .padding(.leading, 17)
                .padding(5)
                .frame(height: 58)
                .background(theme.color(\.background), in: shape)
                .overlay {
                    shape.strokeBorder(current.color(picked ? \.accent : \.line),
                                       lineWidth: picked ? Island.Stroke.picked : Island.Stroke.line)
                }
                Text(theme.name)
                    .islandText(.small)
                    .foregroundStyle(current.color(picked ? \.text : \.dim))
                    .lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(Motion.shade, value: picked)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

// ----- Keys ------------------------------------------------------------------

private struct KeysPage: View {
    @Environment(AppStore.self) private var store
    @Environment(\.cardKeys) private var keys
    @Environment(\.island) private var theme
    @State private var query = ""
    @State private var recording: String?
    @FocusState private var searching: Bool
    /// A note under one command's row: a clash, or a key that cannot be used.
    @State private var note: (command: String, text: String)?

    var body: some View {
        let commands = filtered
        let groups = commands.reduce(into: [String]()) { if !$0.contains($1.group) { $0.append($1.group) } }
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("Find a command or a key", text: $query,
                          prompt: Text("Find a command or a key").foregroundStyle(theme.color(\.faint)))
                    .focused($searching)
                    .islandField()
                Button("Restore defaults") {
                    note = nil
                    for command in commands where command.changed {
                        send(.keys(command: command.id, keys: nil))
                    }
                }
                .buttonStyle(.words)
                .disabled(!commands.contains(where: \.changed))
                .help(query.isEmpty ? "Every command back to its default keys" : "The commands shown back to their default keys")
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(groups, id: \.self) { group in
                        SettingsGroup(title: group) {
                            ForEach(commands.filter { $0.group == group }, id: \.id) { command in
                                KeyLine(
                                    command: command,
                                    recording: recording == command.id,
                                    note: note?.command == command.id ? note?.text : nil,
                                    record: { recording == command.id ? stopRecording() : startRecording(command) },
                                    remove: { remove($0, from: command) },
                                    reset: { reset(command) }
                                )
                            }
                        }
                    }
                }
                .padding(20)
            }
            .overlay {
                if commands.isEmpty { EmptyNote("No command matches “\(query)”") }
            }
        }
        .onAppear { searching = true }
        .onDisappear(perform: stopRecording)
    }

    /// The commands whose label, group or keys match the search.
    private var filtered: [KeyCommand] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return store.keys.commands }
        return store.keys.commands.filter { command in
            var haystack = [command.label, command.group]
            for binding in command.bindings { haystack += [binding.keys, binding.pretty] }
            for keys in command.defaults { haystack += [keys, prettyKeys(keys: keys)] }
            let text = haystack.joined(separator: " ").lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    // ----- recording ------------------------------------------------------

    /// Listens for the next key pressed in the window, before the menus see
    /// it, so recording ⌘Q does not quit.
    private func startRecording(_ command: KeyCommand) {
        note = nil
        recording = command.id
        let id = command.id
        keys?.recorder = { recorded($0, for: id) }
    }

    private func stopRecording() {
        keys?.recorder = nil
        recording = nil
    }

    /// A key arrived while recording (lone modifiers never come as a key).
    private func recorded(_ event: NSEvent, for id: String) {
        stopRecording()
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53 && flags.intersection([.command, .control, .option, .shift]).isEmpty {
            return
        }
        guard let command = store.keys.command(id), let stroke = Self.stroke(event) else {
            NSSound.beep()
            return
        }
        let keys = keystrokeSpelling(stroke: stroke)
        if let error = validateKeys(keys: keys) {
            note = (id, error)
            return
        }
        let labels = conflicts(keys, command)
        note = labels.isEmpty ? nil : (id, "\(prettyKeys(keys: keys)) is also \(labels.joined(separator: ", "))")
        var bound = command.bindings.map(\.keys)
        if !command.bindings.contains(where: { $0.canonical == keys }) {
            bound.append(keys)
        }
        send(.keys(command: id, keys: bound))
    }

    /// The keystroke of a key event, in the core's terms: the key unshifted
    /// with ⇧ as a modifier, named keys by name.
    static func stroke(_ event: NSEvent) -> KeyStroke? {
        let flags = event.modifierFlags
        let key: String
        if let name = KeyMap.named[event.keyCode] {
            key = name
        } else if let base = event.characters(byApplyingModifiers: [])?.lowercased(), !base.isEmpty,
                  !base.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0.value >= 0xF700 })
        {
            key = base
        } else {
            return nil
        }
        return KeyStroke(
            control: flags.contains(.control),
            alt: flags.contains(.option),
            shift: flags.contains(.shift),
            platform: flags.contains(.command),
            function: false,
            key: key
        )
    }

    /// What else answers to `keys` in the command's context, as the core
    /// decides it (however the modifiers are spelled).
    private func conflicts(_ keys: String, _ command: KeyCommand) -> [String] {
        store.core.keyConflicts(keys: keys, commandId: command.id).map(\.label)
    }

    private func remove(_ binding: KeyBinding, from command: KeyCommand) {
        note = nil
        send(.keys(command: command.id, keys: command.bindings.map(\.keys).filter { $0 != binding.keys }))
    }

    private func reset(_ command: KeyCommand) {
        note = nil
        send(.keys(command: command.id, keys: nil))
    }

    private func send(_ edit: SettingsEdit) {
        store.send(.settings(edit: edit))
    }
}

/// One command and its keys.
private struct KeyLine: View {
    let command: KeyCommand
    let recording: Bool
    let note: String?
    let record: () -> Void
    let remove: (KeyBinding) -> Void
    let reset: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        SettingsLine(name: command.label, help: note ?? "") {
            HStack(spacing: 4) {
                if command.changed {
                    IconButton("Reset the keys of \(command.label)", "arrow.uturn.backward", action: reset)
                        .opacity(over ? 1 : 0)
                }
                Button(action: record) {
                    Text(recording ? "Press keys" : command.bindings.isEmpty ? "No key" : "")
                        .foregroundStyle(theme.color(recording ? \.accent : \.dim))
                        .frame(minWidth: recording || command.bindings.isEmpty ? 44 : 0)
                        .overlay {
                            if !recording, !command.bindings.isEmpty {
                                Image(systemName: "plus").font(.system(size: Island.Icon.small, weight: .semibold))
                                    .foregroundStyle(theme.color(\.dim))
                            }
                        }
                        .padding(.horizontal, 8)
                        .frame(minWidth: 24, minHeight: 22)
                        .background(theme.color(\.row), in: .rect(cornerRadius: Island.Radius.key, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Island.Radius.key, style: .continuous)
                                .strokeBorder(theme.color(\.accent), lineWidth: Island.Stroke.check)
                                .opacity(recording ? 1 : 0)
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .opacity(over || recording || command.bindings.isEmpty ? 1 : 0)
                .help(recording ? "Esc leaves it as it was" : "Add a key")
                .accessibilityLabel(recording ? "Press keys" : "Add a key for \(command.label)")
                ForEach(command.bindings, id: \.keys) { binding in
                    KeyChip(text: binding.pretty) { remove(binding) }
                        .accessibilityLabel("Remove \(binding.pretty) from \(command.label)")
                        // Their buttons are only there under the pointer.
                        .accessibilityAction(named: "Add a key", record)
                        .accessibilityAction(named: "Reset the keys", reset)
                }
            }
            .animation(Motion.shade, value: over)
            .animation(Motion.move, value: recording)
            .animation(Motion.move, value: command.bindings)
        }
        .contentShape(.rect)
        .onHover { over = $0 }
        .animation(Motion.move, value: note)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(command.label)
    }
}

/// A key; a click takes it away, and under the pointer it says so.
private struct KeyChip: View {
    let text: String
    let remove: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        Button(action: remove) {
            Text(text)
                .opacity(over ? 0 : 1)
                .overlay {
                    Image(systemName: "xmark")
                        .font(.system(size: Island.Icon.small, weight: .semibold))
                        .foregroundStyle(theme.color(\.dim))
                        .opacity(over ? 1 : 0)
                }
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 22)
                .background(theme.color(\.row), in: .rect(cornerRadius: Island.Radius.key, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .animation(Motion.shade, value: over)
        .help("Take this key away")
    }
}
