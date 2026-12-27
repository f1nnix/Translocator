import AppKit
import Islands
import SwiftUI

/// One of the core's dialogs, drawn from its snapshot. It never closes
/// itself: what it can do sends input, and it goes when the core drops it.
struct DialogView: View {
    let dialog: DialogSnapshot

    var body: some View {
        switch dialog.kind {
        case .input(let d): InputDialog(id: dialog.id, dialog: d)
        case .confirm(let d): ConfirmDialog(id: dialog.id, dialog: d)
        case .message(let title, let message): MessageDialog(id: dialog.id, title: title, message: message)
        case .secret(let title, let message, let text): SecretDialog(id: dialog.id, title: title, message: message, initial: text)
        case .conflict(let d): ConflictDialog(id: dialog.id, dialog: d)
        case .findResults(let title, let count, let version):
            FindResultsDialog(id: dialog.id, title: title, count: count, version: version)
        case .about(let d): AboutDialog(id: dialog.id, dialog: d)
        case .rename(let d): RenameDialog(id: dialog.id, dialog: d)
        case .sync(let d): SyncDialog(id: dialog.id, dialog: d)
        case .properties(let d): PropertiesDialog(id: dialog.id, dialog: d)
        case .bookmarkEdit(let d): BookmarkEditDialog(id: dialog.id, dialog: d)
        case .bookmarks(let d): BookmarksManagerDialog(id: dialog.id, dialog: d)
        }
    }
}

/// A question: what it is about, maybe a field, and the answers as rows, the
/// first already chosen. Return gives it, Esc is no.
struct QuestionCard<Content: View>: View {
    let title: String
    var message = ""
    let answers: [CardAction]
    let cancel: () -> Void
    /// A click beside is no as well; not where the answer matters to others.
    var closesBeside = true
    @ViewBuilder var content: Content
    @State private var picked = 0
    @Environment(\.island) private var theme

    var body: some View {
        FloatingCard(width: 480) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .islandText(.rowStrong)
                    .foregroundStyle(theme.color(\.text))
                    .accessibilityAddTraits(.isHeader)
                if !message.isEmpty {
                    Text(message)
                        .islandText(.small)
                        .foregroundStyle(theme.color(\.dim))
                        .textSelection(.enabled)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Island.Row.text)
            .padding(.vertical, 14)
            content
            Line()
            CardActions(actions: answers, picked: $picked)
        }
        .onCardKey { key in
            if key == .beside {
                if closesBeside { cancel() }
                return true
            }
            return CardActions.take(key, answers, picked: &picked, cancel: cancel)
        }
    }
}

extension QuestionCard where Content == EmptyView {
    init(title: String, message: String, answers: [CardAction], closesBeside: Bool = true, cancel: @escaping () -> Void) {
        self.init(title: title, message: message, answers: answers, cancel: cancel, closesBeside: closesBeside) { EmptyView() }
    }
}

struct InputDialog: View {
    let id: UInt64
    let dialog: InputDialogSnapshot
    @Environment(AppStore.self) private var store
    @State private var text: String?

    var body: some View {
        QuestionCard(title: dialog.title, message: dialog.message, answers: [
            CardAction(id: 0, title: dialog.ok, run: submit),
            CardAction(id: 1, title: "Cancel", key: "esc") { store.dialog(id, .cancel) },
        ], cancel: { store.dialog(id, .cancel) }) {
            CardLineField {
                CardField(text: Binding(get: { text ?? dialog.text }, set: { new in
                    text = new
                    store.dialog(id, .text(text: new))
                }), select: dialog.select)
                    .accessibilityLabel(dialog.message.isEmpty ? dialog.title : dialog.message)
            }
        }
    }

    /// The field's text first, so the core answers with what is shown.
    private func submit() {
        store.dialog(id, .text(text: text ?? dialog.text))
        store.dialog(id, .submit)
    }
}

/// The field of a question, over its whole width between two lines.
private struct CardLineField<Field: View>: View {
    @ViewBuilder var field: Field

    var body: some View {
        VStack(spacing: 0) {
            Line()
            field.padding(.horizontal, Island.Row.text).frame(height: Island.Palette.head)
        }
    }
}

struct ConfirmDialog: View {
    let id: UInt64
    let dialog: ConfirmSnapshot
    @Environment(AppStore.self) private var store

    var body: some View {
        QuestionCard(title: dialog.title, message: message, answers: [
            CardAction(id: 0, title: dialog.ok, danger: dialog.danger) { store.dialog(id, .submit) },
            CardAction(id: 1, title: "Cancel", key: "esc") { store.dialog(id, .cancel) },
        ], cancel: { store.dialog(id, .cancel) })
        .onAppear { if dialog.fromProvider { NSApp.activate() } }
    }

    /// Not a list of the one file the title already names.
    private var message: String {
        guard dialog.message.hasPrefix("• "), !dialog.message.contains("\n") else { return dialog.message }
        return dialog.title.contains(dialog.message.dropFirst(2)) ? "" : dialog.message
    }
}

struct MessageDialog: View {
    let id: UInt64
    let title: String
    let message: String
    @Environment(AppStore.self) private var store
    @Environment(\.windowSize) private var size
    @Environment(\.island) private var theme

    var body: some View {
        QuestionCard(title: title, answers: [
            CardAction(id: 0, title: "Close") { store.dialog(id, .submit) },
        ], cancel: { store.dialog(id, .cancel) }) {
            ViewThatFits(in: .vertical) {
                text
                ScrollView { text }
            }
            .frame(maxHeight: FloatingCard<EmptyView>.room(size, rest: 100))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var text: some View {
        Text(message)
            .font(.system(size: Island.Text.small.size, design: .monospaced))
            .foregroundStyle(theme.color(\.dim))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Island.Row.text)
            .padding(.bottom, 14)
    }
}

struct SecretDialog: View {
    let id: UInt64
    let title: String
    let message: String
    let initial: String
    @Environment(AppStore.self) private var store
    @State private var text: String?

    var body: some View {
        QuestionCard(title: title, message: message, answers: [
            CardAction(id: 0, title: "OK", run: submit),
            CardAction(id: 1, title: "Cancel", key: "esc") { store.dialog(id, .cancel) },
        ], cancel: { store.dialog(id, .cancel) }, closesBeside: false) {
            CardLineField {
                CardField(text: Binding(get: { text ?? initial }, set: { new in
                    text = new
                    store.dialog(id, .text(text: new))
                }), placeholder: "Password", secret: true)
                    .accessibilityLabel("Password")
            }
        }
        // A provider's question may come while the app is in the background.
        .onAppear { NSApp.activate() }
    }

    private func submit() {
        store.dialog(id, .text(text: text ?? initial))
        store.dialog(id, .submit)
    }
}

struct ConflictDialog: View {
    let id: UInt64
    let dialog: ConflictSnapshot
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        QuestionCard(title: dialog.title, message: dialog.location, answers: answers,
                     cancel: { store.dialog(id, .choose(choice: .cancel)) }, closesBeside: false) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                side("Existing", dialog.existing, newer: dialog.newer == .existing)
                side(dialog.incomingLabel, dialog.incoming, newer: dialog.newer == .incoming)
            }
            .islandText(.small)
            .padding(.horizontal, Island.Row.text)
            .padding(.bottom, 14)
            .accessibilityElement(children: .combine)
        }
        .onAppear { NSApp.activate() }
    }

    private func side(_ name: String, _ value: String, newer: Bool) -> some View {
        GridRow {
            Text(name).foregroundStyle(theme.color(\.dim))
            Text(value).foregroundStyle(theme.color(\.text)).monospacedDigit()
            Text(newer ? "newer" : "").foregroundStyle(theme.color(\.accent))
        }
    }

    /// The core's own choice first, giving up last, and under them whether
    /// the answer is for all that are left.
    private var answers: [CardAction] {
        let choices = dialog.choices.filter(\.primary) + dialog.choices.filter { !$0.primary && $0.choice != .cancel }
            + dialog.choices.filter { !$0.primary && $0.choice == .cancel }
        var out = choices.enumerated().map { ix, choice in
            CardAction(id: ix, title: choice.label, key: choice.choice == .cancel ? "esc" : nil) {
                store.dialog(id, .choose(choice: choice.choice))
            }
        }
        out.append(CardAction(id: out.count, title: "Apply to all remaining conflicts", isOn: dialog.applyAll) {
            store.dialog(id, .applyAll(on: !dialog.applyAll))
        })
        return out
    }
}

struct FindResultsDialog: View {
    let id: UInt64
    let title: String
    let count: UInt32
    let version: UInt64
    @Environment(AppStore.self) private var store
    @Environment(\.windowSize) private var size
    @Environment(\.island) private var theme
    @State private var pages = FindPages()
    @State private var picked = 0

    var body: some View {
        let count = Int(count)
        FloatingCard {
            HStack(spacing: 8) {
                Text(title)
                    .islandText(.rowStrong)
                    .foregroundStyle(theme.color(\.text))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("\(count)").font(Island.Text.number.font).foregroundStyle(theme.color(\.dim)).accessibilityLabel("\(count) found")
            }
            .padding(.horizontal, Island.Row.text)
            .frame(height: Island.Palette.head)
            Line()
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(0..<count, id: \.self) { ix in
                            let hit = pages.row(ix, dialog: id, version: version, core: store.core)
                            CardRow(title: hit?.rel ?? "", key: ix == picked ? "⏎" : nil, icon: hit?.isDir == true ? "folder" : "doc",
                                    picked: ix == picked) { store.dialog(id, .pick(index: UInt32(ix))) }
                        }
                    }
                    .padding(.vertical, Island.Palette.inset)
                }
                .frame(height: min(CGFloat(count) * Island.Palette.row + 2 * Island.Palette.inset,
                                   FloatingCard<EmptyView>.room(size, rest: Island.Palette.head)))
                .onChange(of: picked) { scroll.scrollTo(picked) }
            }
        }
        .onCardKey { key in
            switch key {
            case .up: if count > 0 { picked = (picked + count - 1) % count }
            case .down: if count > 0 { picked = (picked + 1) % count }
            case .enter: if picked < count { store.dialog(id, .pick(index: UInt32(picked))) }
            case .escape, .beside: store.dialog(id, .cancel)
            }
            return true
        }
    }
}

/// Search hits fetched by page, dropped when the results change.
@MainActor
final class FindPages {
    private var version: UInt64 = 0
    private var rows: [Int: FoundRow] = [:]

    func row(_ ix: Int, dialog: UInt64, version: UInt64, core: Core) -> FoundRow? {
        if version != self.version {
            self.version = version
            rows.removeAll()
        }
        if let row = rows[ix] { return row }
        let start = (ix / 200) * 200
        for (offset, row) in core.findResults(dialog: dialog, start: UInt32(start), count: 200).enumerated() {
            rows[start + offset] = row
        }
        return rows[ix]
    }
}

struct AboutDialog: View {
    let id: UInt64
    let dialog: AboutSnapshot
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        SheetCard(width: 360) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text(dialog.title).islandText(.rowStrong).foregroundStyle(theme.color(\.text))
                Text(dialog.version).font(Island.Text.number.font)
                Text(dialog.description)
                    .islandText(.row)
                    .foregroundStyle(theme.color(\.text))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(dialog.license)
                    .islandText(.small)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Button("Open the README") { store.dialog(id, .openReadme) }.buttonStyle(.words).focusable(false)
            }
            .foregroundStyle(theme.color(\.dim))
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onCardKey { key in
            guard [.enter, .escape, .beside].contains(key) else { return false }
            store.dialog(id, .cancel)
            return true
        }
    }
}
