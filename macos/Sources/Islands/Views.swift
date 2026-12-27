// The few pieces every window is made of, for SwiftUI.

import SwiftUI

extension EnvironmentValues {
    /// `.environment(\.island, .pine)` on the window changes the theme of all in it.
    @Entry public var island: Island.Theme = .facets
}

extension View {
    /// The one card all panels are in: rounded, with a line round it, no shadow.
    /// Put it `Island.Window.gap` from the window's edges, over `background`.
    public func islandHost() -> some View { modifier(Host()) }

    /// The shade of a row: picked, or fainter under the pointer.
    public func islandRow(picked: Bool = false) -> some View { modifier(Row(picked: picked)) }

    /// A menu, a palette, a toast.
    public func islandFloating(radius: CGFloat = Island.Radius.floating, shadow: Island.Shadow = .menu) -> some View { modifier(Floating(radius: radius, shadow: shadow)) }

    /// Size and weight of a role, and the height of its line.
    public func islandText(_ t: Island.Text) -> some View {
        let f = t.native, own = f.ascender - f.descender + f.leading
        return font(t.font).lineSpacing(max(0, (t.line ?? own) - own))
    }
}

private struct Host: ViewModifier {
    @Environment(\.island) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Island.Radius.host, style: .continuous)
        content
            .background(theme.color(\.host))
            .clipShape(shape)
            .overlay { shape.strokeBorder(theme.color(\.line), lineWidth: Island.touch ? 0 : Island.Stroke.line) }
    }
}

private struct Row: ViewModifier {
    var picked: Bool
    @State private var over = false
    @Environment(\.island) private var theme

    func body(content: Content) -> some View {
        content
            .background(picked ? theme.color(\.row) : over ? theme.color(\.rowHover) : .clear, in: .rect(cornerRadius: Island.Radius.row, style: .continuous))
            .contentShape(.rect)
            .onHover { over = $0 }
            .animation(.islandShade, value: over)
            .animation(.islandShade, value: picked)
    }
}

private struct Floating: ViewModifier {
    var radius: CGFloat, shadow: Island.Shadow
    @Environment(\.island) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background { shape.fill(theme.color(\.floating)).shadow(color: .black.opacity(shadow.opacity), radius: shadow.radius, y: shadow.y) }
            .clipShape(shape.inset(by: -100))
            .overlay { shape.strokeBorder(theme.color(\.line), lineWidth: Island.Stroke.hairline) }
    }
}

/// A button of a bar: `Button("Search", systemImage: "magnifyingglass") {}.buttonStyle(.island)`.
public struct IslandButtonStyle: ButtonStyle {
    var isOn = false

    public func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isOn: isOn) }

    private struct Face: View {
        let configuration: Configuration, isOn: Bool
        @State private var over = false
        @Environment(\.island) private var theme
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let lit = isOn || configuration.isPressed || (over && isEnabled)
            configuration.label
                .labelStyle(.iconOnly)
                .font(.system(size: Island.Icon.bar))
                .foregroundStyle(theme.color(\.dim))
                .opacity(isEnabled ? 1 : 0.35)
                .frame(width: Island.Button.width, height: Island.Button.height)
                .background(lit ? theme.color(\.row) : .clear, in: .rect(cornerRadius: Island.Radius.control, style: .continuous))
                .contentShape(.rect)
                .onHover { over = $0 }
                .animation(.islandShade, value: lit)
        }
    }
}

extension ButtonStyle where Self == IslandButtonStyle {
    public static var island: IslandButtonStyle { IslandButtonStyle() }
    /// A button that stays lit while what it opened is open.
    public static func island(isOn: Bool) -> IslandButtonStyle { IslandButtonStyle(isOn: isOn) }
}
