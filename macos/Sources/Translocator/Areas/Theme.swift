import AppKit
import Islands
import Observation
import SwiftUI

/// The colours of the whole window, in one of the Islands themes or one of
/// the core's schemes turned into one.
///
/// Which theme applies follows the settings (`appearance.light`/`.dark`)
/// and the app's effective appearance, which the store sets from
/// `appearance.mode` (System, Light, Dark). SwiftUI takes the theme from
/// `@Environment(\.island)`, AppKit code its `Shades` from
/// `Theme.shared.colors`; both are observed, so a view that reads a colour
/// redraws when the theme changes.
@MainActor
@Observable
final class Theme {
    static let shared = Theme()

    /// The light and the dark of what is chosen; they may be of two themes.
    private(set) var island: Island.Theme
    /// The effective appearance is dark.
    private(set) var isDark: Bool
    /// The colours in use, as AppKit's.
    private(set) var colors: Shades

    @ObservationIgnored private var appearanceObserver: NSKeyValueObservation?

    private init() {
        let dark = Theme.effectiveDark()
        isDark = dark
        island = .facets
        colors = Shades(Island.Theme.facets, dark: dark)
        observeSettings()
        appearanceObserver = NSApp?.observe(\.effectiveAppearance, options: [.new]) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { Theme.shared.update() } }
        }
    }

    private static func effectiveDark() -> Bool {
        let appearance = NSApp?.effectiveAppearance ?? NSAppearance.currentDrawing()
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// Follows `Snapshot.settings.appearance` without the store knowing.
    private func observeSettings() {
        let store = AppStore.shared
        let appearance = withObservationTracking {
            store.snapshot.settings.appearance
        } onChange: {
            DispatchQueue.main.async { MainActor.assumeIsolated { Theme.shared.observeSettings() } }
        }
        let next = ThemeChoices.theme(light: appearance.light, dark: appearance.dark)
        if next != island { island = next }
        update()
    }

    private func update() {
        let dark = Theme.effectiveDark()
        if dark != isDark { isDark = dark }
        let next = Shades(island, dark: dark)
        if next != colors { colors = next }
    }
}

/// Every theme that can be chosen: those of Islands, then the core's
/// schemes. The settings keep the names, one for the light and one for the
/// dark; "Default" is the core's name for the standard one, Facets.
enum ThemeChoices {
    struct Choice: Identifiable {
        var light, dark: String
        var theme: Island.Theme
        var id: String { theme.id }

        /// For the light and the dark at once.
        @MainActor
        func use(_ store: AppStore) {
            store.send(.settings(edit: .lightTheme(name: light)))
            store.send(.settings(edit: .darkTheme(name: dark)))
        }
    }

    @MainActor static let all: [Choice] = {
        let schemes = Dictionary(uniqueKeysWithValues: themeChoices(dark: true).map { ($0.scheme, $0.name) })
        let light = themeChoices(dark: false)
        var all = Island.Theme.all.map { Choice(light: $0.name, dark: $0.name, theme: $0) }
        if let standard = light.first, let dark = schemes[standard.scheme] {
            all[0].light = standard.name
            all[0].dark = dark
        }
        for choice in light.dropFirst() {
            guard let name = schemes[choice.scheme], let l = seeds(scheme: choice.name, dark: false),
                  let d = seeds(scheme: name, dark: true) else { continue }
            let theme = Island.Theme(id: choice.scheme, name: choice.scheme, light: l, dark: d)
            all.append(Choice(light: choice.name, dark: name, theme: theme))
        }
        return all
    }()

    /// The theme the settings name. A name nobody knows is the standard one.
    @MainActor static func theme(light: String, dark: String) -> Island.Theme {
        let l = all.first { $0.light == light } ?? all[0]
        let d = all.first { $0.dark == dark } ?? all[0]
        if l.id == d.id { return l.theme }
        var theme = l.theme
        theme.id = "\(l.id)+\(d.id)"
        theme.dark = d.theme.dark
        return theme
    }

    /// The core's scheme as the few colours an Islands theme is made of.
    private static func seeds(scheme name: String, dark: Bool) -> Island.Theme.Seeds? {
        guard let p = palette(name: name), p.dark == dark, let host = Island.Ink(p.background) else { return nil }
        func between(_ a: String, _ b: String) -> String {
            guard let a = Island.Ink(a), let b = Island.Ink(b) else { return a }
            return a.mixed(with: b, 0.5).hex
        }
        // The background is behind the host: a scheme whose second ground
        // is the lighter one leaves it to be mixed.
        let black = Island.Ink(r: 0, g: 0, b: 0)
        let behind = Island.Ink(p.chrome).map { $0.contrast(with: black) < host.contrast(with: black) } ?? false
        return Island.Theme.Seeds(
            host: p.background, text: p.foreground, accent: p.accent, background: behind ? p.chrome : nil,
            facets: [p.yellow, between(p.yellow, p.red), p.red, p.magenta, between(p.magenta, p.blue), p.blue]
        )
    }
}

/// The colours of a theme in one look, for AppKit.
struct Shades: Equatable {
    let ink: Island.Colors
    let isDark: Bool
    let background, host, floating, text, dim, faint, accent, line: NSColor
    let fill, row, rowHover, picked, selection, highlight, error: NSColor

    init(_ theme: Island.Theme, dark: Bool) {
        let c = theme.colors(dark: dark)
        ink = c
        isDark = dark
        background = c.background.native
        host = c.host.native
        floating = c.floating.native
        text = c.text.native
        dim = c.dim.native
        faint = c.faint.native
        accent = c.accent.native
        line = c.line.native
        fill = c.fill.native
        row = c.row.native
        rowHover = c.rowHover.native
        picked = c.picked.native
        selection = c.selection.native
        highlight = c.highlight.native
        error = c.error.native
    }

    /// Of an icon: in a theme of one colour `dim`, and the picked one's the accent.
    func icon(_ facet: Island.Facet, picked: Bool = false) -> NSColor { ink[facet, picked: picked].native }

    static func == (a: Shades, b: Shades) -> Bool { a.ink == b.ink && a.isDark == b.isDark }
}

/// Of code, the same in every theme (`code-colours` of the tokens, which
/// the Swift package doesn't carry).
struct CodeColors {
    let keyword, string, number, type, function, property: NSColor

    init(dark: Bool) {
        func ink(_ light: String, _ inDark: String) -> NSColor { Island.Ink(dark ? inDark : light)?.native ?? .textColor }
        keyword = ink("#A3358F", "#D98AC9")
        string = ink("#3D7A2A", "#9CC58B")
        number = ink("#A05A12", "#D9A772")
        type = ink("#1D7F7A", "#7CC4C0")
        function = ink("#2A66AE", "#7FB2E5")
        property = ink("#7A6413", "#C3B07A")
    }
}
