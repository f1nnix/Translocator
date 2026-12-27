import Islands
import SwiftUI

/// The multi-rename dialog (`DialogKindSnapshot.rename`), after the GPUI
/// shell's `crates/translocator/src/rename.rs`.
///
/// The masks with their placeholder buttons, find / replace with Regex and
/// Match case, the counter, the case picker, and the preview ("old → new",
/// problems in red), fetched by range from `Core.renamePreview` and dropped
/// when `previewVersion` moves. Every edit is `Input.rename(dialog:input:)`;
/// the counts, notes and whether Rename can run come back in the snapshot.
/// Rename (or Return) is `RenameInput.apply`: with problems the dialog stays.
struct RenameDialog: View {
    let id: UInt64
    let dialog: RenameSnapshot
    @Environment(AppStore.self) private var store
    @FocusState private var focus: RenameField?
    @State private var pages = PagedRows<RenamePreviewRow>()

    @Environment(\.island) private var theme

    var body: some View {
        FormCard(title: dialog.title, width: 860, height: 600, cancel: cancel) {
            masks
            Text(dialog.help)
                .islandText(.small)
                .foregroundStyle(theme.color(\.dim))
                .fixedSize(horizontal: false, vertical: true)
            preview.frame(maxHeight: .infinity)
        } foot: {
            VStack(alignment: .leading, spacing: 1) {
                Text(dialog.summary)
                if let problems = dialog.problemsText { Text(problems).foregroundStyle(theme.color(\.error)) }
                if let note = dialog.elevatedNote { Text(note).foregroundStyle(theme.color(\.error)) }
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button("Cancel", action: cancel).buttonStyle(.words)
            Button("Rename") { send(.apply) }.buttonStyle(.filled).disabled(!dialog.canApply)
        }
        .islandText(.row)
        .foregroundStyle(theme.color(\.text))
        .onAppear { focus = .name }
        .onCardKey { key in
            switch key {
            case .enter: if dialog.canApply { send(.apply) }
            case .escape: cancel()
            default: return key == .beside
            }
            return true
        }
    }

    private func cancel() { store.dialog(id, .cancel) }

    // ----- the masks ----------------------------------------------------------

    private var masks: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                label("Name")
                HStack(spacing: 4) {
                    field(.name)
                    tokens(dialog.nameTokens, into: .name)
                }
            }
            GridRow {
                label("Extension")
                HStack(spacing: 4) {
                    field(.ext).frame(maxWidth: 180)
                    tokens(dialog.extTokens, into: .ext)
                    Spacer(minLength: 0)
                    Pills(items: dialog.cases.map { .init(value: $0.case, title: $0.label) }, chosen: dialog.case) {
                        send(.caseChange(change: $0))
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Case")
                }
            }
            GridRow {
                label("Find")
                HStack(spacing: 8) {
                    field(.find)
                    Text("Replace").islandText(.small).foregroundStyle(theme.color(\.dim))
                    field(.replace)
                    Toggle("Regex", isOn: Binding(get: { dialog.regex }, set: { send(.regex(on: $0)) }))
                        .toggleStyle(.checkbox)
                        .fixedSize()
                    Toggle("Match case", isOn: Binding(get: { dialog.matchCase }, set: { send(.matchCase(on: $0)) }))
                        .toggleStyle(.checkbox)
                        .fixedSize()
                }
            }
            GridRow {
                label("Counter")
                HStack(spacing: 8) {
                    Group {
                        Text("from")
                        field(.start, label: "Counter start").frame(width: 60)
                        Text("step")
                        field(.step, label: "Counter step").frame(width: 60)
                        Text("digits")
                        field(.digits, label: "Counter digits").frame(width: 60)
                    }
                    .islandText(.small)
                    .foregroundStyle(theme.color(\.dim))
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).islandText(.small).foregroundStyle(theme.color(\.dim)).frame(width: 60, alignment: .leading)
    }

    private func field(_ field: RenameField, label: String? = nil) -> some View {
        let text = dialog.fields.first { $0.field == field }
        return CoreTextField(
            placeholder: text?.placeholder ?? "",
            core: text?.text ?? "",
            send: { send(.text(field: field, text: $0)) }
        )
        .islandField()
        .accessibilityLabel(label ?? field.label)
        .focused($focus, equals: field)
    }

    /// Placeholder buttons: each appends its token and puts the keyboard
    /// back in the field.
    private func tokens(_ tokens: [String], into field: RenameField) -> some View {
        HStack(spacing: 0) {
            ForEach(tokens, id: \.self) { token in
                Button(token) {
                    send(.insert(field: field, token: token))
                    focus = field
                }
                .buttonStyle(.words)
                .fixedSize()
                .focusable(false)
                .help("Insert \(token) into the \(field.label.lowercased())")
                .accessibilityLabel("Insert \(token)")
            }
        }
    }

    // ----- the preview --------------------------------------------------------

    @ViewBuilder
    private var preview: some View {
        if let error = dialog.error {
            FormError(text: error)
        } else {
            let version = dialog.previewVersion
            FormRows(count: Int(dialog.previewCount), label: "Preview") { ix in
                PreviewRow(row: pages.row(ix, version: version) { start, count in
                    store.core.renamePreview(dialog: id, start: start, count: count)
                })
            }
        }
    }

    private func send(_ input: RenameInput) {
        store.send(.rename(dialog: id, input: input))
    }
}

/// The rows of a form, 32 high between hairlines, in a box with a line.
struct FormRows<RowView: View>: View {
    let count: Int
    let label: String
    @ViewBuilder let row: (Int) -> RowView
    @Environment(\.island) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Island.Radius.block, style: .continuous)
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { ix in
                    row(ix)
                        .padding(.horizontal, Island.Page.cellX)
                        .frame(height: Island.Base.row)
                        .overlay(alignment: .bottom) { Line(width: Island.Stroke.hairline) }
                }
            }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.color(\.line), lineWidth: Island.Stroke.line) }
        .accessibilityLabel(label)
    }
}

/// What went wrong, where the rows would be.
struct FormError: View {
    let text: String
    @Environment(\.island) private var theme

    var body: some View {
        ScrollView {
            Text(text)
                .islandText(.small)
                .foregroundStyle(theme.color(\.error))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
        }
        .background(theme.color(\.fill), in: .rect(cornerRadius: Island.Radius.block, style: .continuous))
    }
}

private struct PreviewRow: View {
    let row: RenamePreviewRow?
    @Environment(\.island) private var theme

    var body: some View {
        if let row {
            HStack(spacing: 8) {
                Text(row.old).foregroundStyle(theme.color(\.dim)).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right")
                    .font(.system(size: Island.Icon.small, weight: .semibold))
                    .foregroundStyle(theme.color(\.faint))
                    .accessibilityHidden(true)
                Text(row.new)
                    .fontWeight(row.changed ? .semibold : .regular)
                    .foregroundStyle(theme.color(row.problem != nil ? \.error : row.changed ? \.text : \.dim))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let problem = row.problem {
                    Text(problem)
                        .islandText(.small)
                        .foregroundStyle(theme.color(\.error))
                        .frame(maxWidth: 230, alignment: .leading)
                        .help(problem)
                }
            }
            .islandText(.row)
            .lineLimit(1)
            .truncationMode(.middle)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.problem.map { "\(row.old) to \(row.new), \($0)" } ?? "\(row.old) to \(row.new)")
        } else {
            Color.clear
        }
    }
}

extension RenameField {
    /// What VoiceOver calls the field.
    var label: String {
        switch self {
        case .name: "Name mask"
        case .ext: "Extension mask"
        case .find: "Find"
        case .replace: "Replace with"
        case .start: "Counter start"
        case .step: "Counter step"
        case .digits: "Counter digits"
        }
    }
}

/// A text field whose text the core owns, as the GPUI shell's `CoreInput`:
/// every edit is sent whole, and a change the core makes of its own (a
/// placeholder button) replaces the field's text. The core's answers lag
/// the typing, so its echoes of what was sent are told apart from its own
/// changes and never overwrite what has been typed since.
struct CoreTextField: View {
    let placeholder: String
    /// The core's text.
    let core: String
    let send: (String) -> Void
    /// What the field shows while edits are in flight; nil shows `core`.
    @State private var local: String?
    /// The texts sent that the core has not shown back yet, oldest first.
    @State private var pending: [String] = []

    var body: some View {
        TextField(placeholder, text: Binding(
            get: { local ?? core },
            set: { new in
                guard new != (local ?? core) else { return }
                local = new
                pending.append(new)
                send(new)
            }
        ))
        .onChange(of: core) { _, core in
            if let ix = pending.firstIndex(of: core) {
                // An echo of an edit sent (some may have been skipped).
                pending.removeFirst(ix + 1)
                if pending.isEmpty, local == core { local = nil }
                return
            }
            // A change of the core's own.
            pending.removeAll()
            local = nil
        }
    }
}

/// Rows of a long list fetched from the core by page, dropped when the
/// list's version moves.
@MainActor
final class PagedRows<Row> {
    private var version: UInt64 = 0
    private var rows: [Int: Row] = [:]
    private let page = 200

    func row(_ ix: Int, version: UInt64, fetch: (UInt32, UInt32) -> [Row]) -> Row? {
        if version != self.version {
            self.version = version
            rows.removeAll()
        }
        if let row = rows[ix] { return row }
        let start = (ix / page) * page
        for (offset, row) in fetch(UInt32(start), UInt32(page)).enumerated() {
            rows[start + offset] = row
        }
        return rows[ix]
    }
}
