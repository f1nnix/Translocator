import AppKit
import Islands
import SwiftUI

// What lies over the main window: the settings, the core's dialogs, each on
// the one it was opened from, and the palette. No sheet is the system's.

enum CardID: Hashable {
    case settings, dialog(UInt64), palette
}

/// What a card can be told by a key, or by a click beside it.
enum CardKey {
    case up, down, enter, escape, beside

    init?(_ event: NSEvent) {
        let held = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if held == .command, event.charactersIgnoringModifiers == "." { self = .escape; return }
        guard held.isEmpty else { return nil }
        switch event.keyCode {
        case 126: self = .up
        case 125: self = .down
        case 36, 76:
            // The key that opened a card may still be held.
            if event.isARepeat { return nil }
            self = .enter
        case 53: self = .escape
        default: return nil
        }
    }
}

/// The keys of the card on top. A card says what they do with `onCardKey`.
@MainActor
final class CardKeys {
    fileprivate var actions: [CardID: (CardKey) -> Bool] = [:]
    /// Takes every key while one is being recorded.
    var recorder: ((NSEvent) -> Void)?
}

extension EnvironmentValues {
    @Entry var cardID: CardID?
    @Entry var cardKeys: CardKeys?
    /// Of the main window, for what lies over it.
    @Entry var windowSize: CGSize = .zero
}

extension View {
    /// Answers whether the key was taken; one that was not goes on to the
    /// field with the keyboard.
    func onCardKey(_ action: @escaping (CardKey) -> Bool) -> some View { modifier(OnCardKey(action: action)) }
}

private struct OnCardKey: ViewModifier {
    let action: (CardKey) -> Bool
    @Environment(\.cardID) private var id
    @Environment(\.cardKeys) private var keys

    func body(content: Content) -> some View {
        // Set with every drawing: the action holds the state it was made with.
        let _ = id.map { keys?.actions[$0] = action }
        content.onDisappear { if let id { keys?.actions[id] = nil } }
    }
}

struct Cards: View {
    let size: CGSize
    @Environment(AppStore.self) private var store
    @State private var keys = CardKeys()

    private var cards: [CardID] {
        (store.window.settings != nil ? [.settings] : []) + store.snapshot.dialogs.map { .dialog($0.id) }
            + (store.window.palette ? [.palette] : [])
    }

    var body: some View {
        let cards = cards
        ZStack {
            CardGround(cards: cards, keys: keys, store: store)
            ForEach(cards, id: \.self) { id in
                card(id)
                    .environment(\.cardID, id)
                    .allowsHitTesting(id == cards.last)
                    .accessibilityHidden(id != cards.last)
                    .accessibilityAddTraits(.isModal)
                    .transition(.floating)
            }
        }
        .animation(Motion.appear, value: cards)
        .environment(\.cardKeys, keys)
        .environment(\.windowSize, size)
    }

    @ViewBuilder
    private func card(_ id: CardID) -> some View {
        switch id {
        case .settings: SettingsView()
        case .palette: PaletteView()
        case .dialog(let id):
            if let dialog = store.snapshot.dialogs.first(where: { $0.id == id }) { DialogView(dialog: dialog) }
        }
    }
}

/// Under the cards: it takes the clicks beside them and the keyboard from
/// the files, and gives it back when the last card has gone.
private struct CardGround: NSViewRepresentable {
    let cards: [CardID]
    let keys: CardKeys
    let store: AppStore

    func makeNSView(context: Context) -> CardGroundView { CardGroundView(keys: keys, store: store) }
    func updateNSView(_ view: CardGroundView, context: Context) { view.show(cards) }
}

private final class CardGroundView: NSView {
    private let keys: CardKeys
    private let store: AppStore
    private var cards: [CardID] = []
    /// What had the keyboard before the first card.
    private weak var last: NSView?
    /// The same of every card another one lies on.
    private var held: [CardID: Weak] = [:]
    private var monitor: Any?

    private struct Weak { weak var view: NSView? }

    init(keys: CardKeys, store: AppStore) {
        (self.keys, self.store) = (keys, store)
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { !cards.isEmpty }
    override func hitTest(_ point: NSPoint) -> NSView? { cards.isEmpty ? nil : super.hitTest(point) }
    override func keyDown(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func mouseDown(with event: NSEvent) { tell(.beside) }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.take(event) ?? false } ? nil : event
        }
    }

    private func take(_ event: NSEvent) -> Bool {
        guard let window, event.window === window, !cards.isEmpty, window.attachedSheet == nil else { return false }
        if let recorder = keys.recorder {
            recorder(event)
            return true
        }
        // Return and Esc are the input method's while it is composing.
        if let text = window.firstResponder as? NSTextView, text.hasMarkedText() { return false }
        guard let key = CardKey(event) else { return false }
        return tell(key)
    }

    @discardableResult
    private func tell(_ key: CardKey) -> Bool {
        guard let top = cards.last else { return false }
        return keys.actions[top]?(key) ?? false
    }

    func show(_ next: [CardID]) {
        guard next != cards else { return }
        let old = cards
        cards = next
        let now = holder
        if old.isEmpty {
            last = now
        } else if let top = old.last, next.contains(top) {
            held[top] = Weak(view: now)
        }
        // After the update: the fields of a new card take the keyboard too.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.passKeyboard(from: now, back: next.last.map { old.contains($0) } ?? true) }
        }
    }

    private func passKeyboard(from before: NSView?, back: Bool) {
        guard let window else { return }
        guard let top = cards.last else {
            let last = last
            (self.last, held) = (nil, [:])
            store.uncovered(last)
            return
        }
        if back, let view = held.removeValue(forKey: top)?.view, view.window === window {
            window.makeFirstResponder(view)
        } else if holder == nil || holder === before {
            window.makeFirstResponder(self)
        }
    }

    /// The view with the keyboard; of a field, the field and not its editor.
    private var holder: NSView? {
        guard let responder = window?.firstResponder else { return nil }
        if let editor = responder as? NSTextView, editor.isFieldEditor { return editor.delegate as? NSView }
        return responder as? NSView
    }
}

// ----- the two shapes of a card ------------------------------------------------

/// The palette's: near the top, on the floating colour.
struct FloatingCard<Content: View>: View {
    var width = Island.Palette.width
    @ViewBuilder var content: Content
    @Environment(\.windowSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(width: max(min(width, size.width - 40), 0))
            .islandFloating(radius: Island.Radius.palette, shadow: .palette)
            .clipShape(.rect(cornerRadius: Island.Radius.palette, style: .continuous).inset(by: -80))
            .padding(.top, max(24, (size.height * 0.14).rounded()))
            .frame(maxHeight: .infinity, alignment: .top)
    }

    /// The highest a list in it can be, with `rest` of the card taken.
    static func room(_ size: CGSize, rest: CGFloat) -> CGFloat {
        max(min(Island.Palette.listMax, size.height - max(24, size.height * 0.14) - rest - 20), Island.Palette.row)
    }
}

/// The settings': in the middle, on the host's colour, for what has more to
/// fill in than a line.
struct SheetCard<Content: View>: View {
    var width = Island.Window.sheetWidth
    /// Nil: as high as what is in it.
    var height: CGFloat?
    @ViewBuilder var content: Content
    @Environment(\.windowSize) private var size
    @Environment(\.island) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Island.Radius.host, style: .continuous)
        // Clear of the window's own buttons.
        let most = max(size.height - 4 * Island.Window.lightsCenter + 24, 0)
        AtMost(height: most) { VStack(alignment: .leading, spacing: 0) { content } }
            .frame(width: max(min(width, size.width - 40), 0), height: height.map { min($0, most) })
            .background { shape.fill(theme.color(\.host)).shadow(color: .black.opacity(Island.Shadow.palette.opacity), radius: Island.Shadow.palette.radius, y: Island.Shadow.palette.y) }
            .clipShape(shape.inset(by: -80))
            .overlay { shape.strokeBorder(theme.color(\.line), lineWidth: Island.Stroke.hairline) }
    }
}

/// As high as what is in it, up to a height, which it is offered.
struct AtMost: Layout {
    let height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let offer = min(proposal.height ?? height, height)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: offer)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A form of the core's: its name and a cross, the fields, and at the foot
/// what can be done.
struct FormCard<Content: View, Foot: View>: View {
    let title: String
    var width = Island.Window.sheetWidth
    var height: CGFloat?
    let cancel: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var foot: Foot
    @Environment(\.island) private var theme

    var body: some View {
        SheetCard(width: width, height: height) {
            HStack(spacing: 0) {
                Text(title)
                    .islandText(.rowStrong)
                    .foregroundStyle(theme.color(\.text))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                IconButton("Close", "xmark", key: "esc", action: cancel)
            }
            .padding(.leading, 20)
            .padding(.trailing, Island.Base.card)
            .frame(height: 48)
            Line()
            if height == nil {
                ViewThatFits(in: .vertical) {
                    fields
                    ScrollView { fields }
                }
            } else {
                fields
            }
            Line()
            HStack(spacing: Island.Button.edge) { foot }
                .islandText(.small)
                .foregroundStyle(theme.color(\.dim))
                .padding(.leading, 20)
                .padding(.trailing, Island.Base.card)
                .frame(minHeight: 52)
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: .topLeading)
    }
}

// ----- rows of what can be done ---------------------------------------------------

/// One thing a card can do, as a row of the palette.
struct CardAction: Identifiable {
    let id: Int
    let title: String
    var key: String?
    var danger = false
    /// Of a switch among the rows: whether it is on.
    var isOn: Bool?
    let run: () -> Void
}

struct CardActions: View {
    let actions: [CardAction]
    @Binding var picked: Int

    var body: some View {
        VStack(spacing: 0) {
            ForEach(actions) { action in
                CardRow(title: action.title, key: action.key ?? (action.id == picked ? "⏎" : nil), danger: action.danger,
                        check: action.isOn, picked: action.id == picked, text: Island.Row.text, run: action.run)
            }
        }
        .padding(.vertical, Island.Palette.inset)
    }

    /// What the keys do to a card with these rows.
    static func take(_ key: CardKey, _ actions: [CardAction], picked: inout Int, cancel: () -> Void) -> Bool {
        guard let at = actions.firstIndex(where: { $0.id == picked }) else { return false }
        switch key {
        case .up: picked = actions[(at + actions.count - 1) % actions.count].id
        case .down: picked = actions[(at + 1) % actions.count].id
        case .enter: actions[at].run()
        case .escape: cancel()
        case .beside: return false
        }
        return true
    }
}

/// A row of the palette and of what looks like it.
struct CardRow: View {
    let title: String
    var match: [Range<String.Index>] = []
    var detail: String?
    var key: String?
    var icon: String?
    var facet: Island.Facet?
    var danger = false
    var check: Bool?
    let picked: Bool
    var text = Island.Palette.text
    let run: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        Button(action: run) {
            HStack(spacing: 0) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: Island.Icon.row))
                        .foregroundStyle(facet.map { facet in theme.color { $0[facet] } } ?? theme.color(\.dim))
                        .frame(width: 24)
                        .padding(.leading, 12)
                        .padding(.trailing, text - 36)
                } else {
                    Color.clear.frame(width: text)
                }
                Text(marked)
                    .islandText(.row)
                    .foregroundStyle(theme.color(danger ? \.error : \.text))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 12)
                if let detail {
                    Text(detail).islandText(.small).foregroundStyle(theme.color(\.dim)).lineLimit(1).truncationMode(.middle)
                        .layoutPriority(-1)
                }
                if let check {
                    Image(systemName: check ? "checkmark.square.fill" : "square")
                        .font(.system(size: Island.Icon.row))
                        .foregroundStyle(theme.color(check ? \.accent : \.dim))
                }
                if let key {
                    Text(key).islandText(.small).foregroundStyle(theme.color(\.dim)).fixedSize().padding(.leading, 12)
                }
            }
            .padding(.trailing, Island.Row.text)
            .frame(height: Island.Palette.row)
            .background {
                RoundedRectangle(cornerRadius: Island.Radius.row, style: .continuous)
                    .fill(theme.color(picked ? \.picked : \.rowHover))
                    .opacity(picked || over ? 1 : 0)
                    .padding(.horizontal, Island.Palette.inset)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { over = $0 }
        .animation(Motion.shade, value: picked)
        .animation(Motion.shade, value: over)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private var marked: AttributedString {
        var out = AttributedString(title)
        for range in match {
            guard let from = AttributedString.Index(range.lowerBound, within: out),
                  let to = AttributedString.Index(range.upperBound, within: out) else { continue }
            out[from..<to].font = Island.Text.rowStrong.font
        }
        return out
    }
}
