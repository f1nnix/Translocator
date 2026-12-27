import AppKit
import Islands
import SwiftUI

// The parts the windows are made of, from the tokens of Islands.

/// A line between two panels, or between two strips of one.
struct Line: View {
    enum Direction { case across, down }
    var direction = Direction.across
    var width = Island.Stroke.line
    @Environment(\.island) private var theme

    var body: some View {
        theme.color(\.line)
            .frame(width: direction == .down ? width : nil, height: direction == .across ? width : nil)
            .accessibilityHidden(true)
    }
}

/// The bar of a panel: 38 high, its buttons 5 from the top and 8 from the
/// edges. What is empty in it drags the window.
struct Bar<Content: View>: View {
    /// Kept free for the window's buttons.
    var room: CGFloat = 0
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: Island.Button.step - Island.Button.width) { content }
            .frame(height: Island.Button.height)
            .padding(.top, Island.Window.barTop)
            .padding(.leading, max(room, Island.Button.edge))
            .padding(.trailing, Island.Button.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Island.Window.bar, alignment: .top)
            .background(WindowGrip())
    }
}

/// An icon button of a bar with its name as the tooltip, and the key that
/// does the same.
struct IconButton: View {
    let name: String
    let icon: String
    var key: String?
    var isOn = false
    let action: () -> Void

    init(_ name: String, _ icon: String, key: String? = nil, isOn: Bool = false, action: @escaping () -> Void) {
        (self.name, self.icon, self.key, self.isOn, self.action) = (name, icon, key, isOn, action)
    }

    var body: some View {
        Button(name, systemImage: icon, action: action)
            .buttonStyle(.island(isOn: isOn))
            .focusable(false)
            .help(key.map { "\(name) (\($0))" } ?? name)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Words to press inside a panel: the accent, 12, without a frame.
struct WordButtonStyle: ButtonStyle {
    var danger = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, danger: danger) }

    private struct Face: View {
        let configuration: Configuration
        let danger: Bool
        @State private var over = false
        @Environment(\.island) private var theme
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let lit = isEnabled && (over || configuration.isPressed)
            configuration.label
                .islandText(.small)
                .foregroundStyle(theme.color(danger ? \.error : \.accent))
                .opacity(isEnabled ? 1 : 0.35)
                .padding(.horizontal, Island.Row.inset)
                .frame(height: Island.Button.height)
                .background(lit ? theme.color(\.row) : .clear, in: .rect(cornerRadius: Island.Radius.control, style: .continuous))
                .contentShape(.rect)
                .onHover { over = $0 }
                .animation(.islandShade, value: lit)
        }
    }
}

/// The one filled button of a screen.
struct FilledButtonStyle: ButtonStyle {
    var danger = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, danger: danger) }

    private struct Face: View {
        let configuration: Configuration
        let danger: Bool
        @Environment(\.island) private var theme
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .islandText(.button)
                .lineLimit(1)
                .foregroundStyle(theme.color(\.host))
                .padding(.horizontal, Island.Button.pad)
                .padding(.vertical, Island.Button.padY)
                .background(theme.color(danger ? \.error : \.accent), in: .rect(cornerRadius: Island.Radius.floating, style: .continuous))
                .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.8 : 1)
                .contentShape(.rect)
                .animation(.islandShade, value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == WordButtonStyle {
    static var words: WordButtonStyle { WordButtonStyle() }
}

extension ButtonStyle where Self == FilledButtonStyle {
    static var filled: FilledButtonStyle { FilledButtonStyle() }
}

/// A choice of a few. The chosen one has a shade, which moves, and medium
/// type; each is as wide as if it were chosen, so choosing moves nothing.
struct Pills<Value: Hashable>: View {
    struct Item: Identifiable {
        let value: Value
        let title: String
        var icon: String?
        var id: Value { value }
    }

    let items: [Item]
    let chosen: Value
    var height = Island.Base.pill
    let choose: (Value) -> Void
    @Namespace private var shade
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let isOn = item.value == chosen
                Button { choose(item.value) } label: {
                    HStack(spacing: 6) {
                        if let icon = item.icon { Image(systemName: icon).font(.system(size: Island.Icon.row)) }
                        PillTitle(title: item.title, isOn: isOn)
                    }
                    .foregroundStyle(theme.color(isOn ? \.text : \.dim))
                    .padding(.horizontal, 9)
                    .frame(height: height)
                    .background {
                        if isOn {
                            RoundedRectangle(cornerRadius: Island.Radius.control, style: .continuous)
                                .fill(theme.color(\.row))
                                .matchedGeometryEffect(id: "chosen", in: shade)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .animation(Motion.move, value: chosen)
        .fixedSize()
    }
}

/// A title that takes the room of its medium self, chosen or not.
struct PillTitle: View {
    let title: String
    let isOn: Bool

    var body: some View {
        ZStack {
            Text(title).fontWeight(.medium).opacity(isOn ? 1 : 0)
            Text(title).opacity(isOn ? 0 : 1)
        }
        .font(Island.Text.small.font)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

extension View {
    /// A field: a shade, 26 high, without a border.
    func islandField(mono: Bool = false) -> some View { modifier(IslandField(mono: mono)) }
}

private struct IslandField: ViewModifier {
    let mono: Bool
    @Environment(\.island) private var theme

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(mono ? .system(size: Island.Text.small.size, design: .monospaced) : Island.Text.row.font)
            .foregroundStyle(theme.color(\.text))
            .padding(.horizontal, Island.Base.cell)
            .frame(height: Island.Button.height)
            .background(theme.color(\.row), in: .rect(cornerRadius: Island.Radius.control, style: .continuous))
    }
}

/// How far a job is: a thin line in the accent. Without a number it breathes.
struct ProgressLine: View {
    let fraction: Double?
    @Environment(\.island) private var theme
    @State private var over = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.color(\.row))
                if let fraction {
                    Capsule().fill(theme.color(\.accent))
                        .frame(width: max(geo.size.height, geo.size.width * min(max(fraction, 0), 1)))
                        .animation(Motion.move, value: fraction)
                } else {
                    Capsule().fill(theme.color(\.accent)).opacity(over ? 0.7 : 0.25)
                        .onAppear {
                            guard Motion.shared.moves else { return }
                            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { over = true }
                        }
                }
            }
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(fraction.map { "\(Int($0 * 100)) percent" } ?? "Working")
    }
}

/// A few words in the middle of an empty place, and maybe one to press.
struct EmptyNote<Action: View>: View {
    let text: String
    var isError = false
    @ViewBuilder var action: Action
    @Environment(\.island) private var theme

    var body: some View {
        VStack(spacing: 6) {
            Text(text)
                .islandText(.row)
                .foregroundStyle(theme.color(isError ? \.error : \.dim))
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            action
        }
        .padding(.horizontal, Island.Row.text)
        .frame(maxWidth: Island.Toast.max)
    }
}

extension EmptyNote where Action == EmptyView {
    init(_ text: String, isError: Bool = false) { self.init(text: text, isError: isError) { EmptyView() } }
}
