// A theme is a few colours for the light and the dark. Every other shade is
// mixed from them, so a new theme takes three colours, not thirty.

import Foundation

extension Island {
    public struct Theme: Codable, Hashable, Sendable, Identifiable {
        public enum Design: String, Codable, Sendable { case system, serif, rounded, mono }

        /// `#RRGGBB` each. What is nil is mixed.
        public struct Seeds: Codable, Hashable, Sendable {
            public var host, text, accent: String
            public var background, selection, highlight: String?
            /// Six, in the order of `Facet`. Without them the theme is of one colour.
            public var facets: [String]?

            public init(host: String, text: String, accent: String, background: String? = nil, selection: String? = nil, highlight: String? = nil, facets: [String]? = nil) {
                (self.host, self.text, self.accent) = (host, text, accent)
                (self.background, self.selection, self.highlight, self.facets) = (background, selection, highlight, facets)
            }
        }

        public var id, name: String
        public var design: Design
        /// Of the text that is read; the interface keeps its own sizes.
        public var size, line, column: Double
        public var light, dark: Seeds

        public init(id: String, name: String, design: Design = .system, size: Double = 15, line: Double = 1.6, column: Double = 620, light: Seeds, dark: Seeds) {
            (self.id, self.name, self.design) = (id, name, design)
            (self.size, self.line, self.column, self.light, self.dark) = (size, line, column, light, dark)
        }

        public func colors(dark isDark: Bool) -> Colors { Colors(isDark ? dark : light, dark: isDark) }
    }

    /// The six colours of the icon, clockwise. Each has a place of its own.
    public enum Facet: Int, CaseIterable, Sendable {
        case amber, orange, coral, pink, violet, indigo

        /// For the things of a list, one after another.
        public static func of(_ index: Int) -> Facet { allCases[((index % 6) + 6) % 6] }
    }

    /// Every colour of a theme in one look.
    public struct Colors: Equatable, Sendable {
        public var background, host, floating, text, dim, faint, accent, line, fill, row, rowHover, picked, selection, highlight: Ink
        private var facets: [Ink]?
        private var dark: Bool

        public init(_ s: Theme.Seeds, dark: Bool) {
            func part(_ p: (Double, Double)) -> Double { dark ? p.1 : p.0 }
            let d = dark ? Theme.facets.dark : Theme.facets.light
            let host = Ink(s.host) ?? Ink(d.host)!, text = Ink(s.text) ?? Ink(d.text)!, accent = Ink(s.accent) ?? Ink(d.accent)!
            self.dark = dark
            (self.host, self.text, self.accent) = (host, text, accent)
            background = s.background.flatMap(Ink.init) ?? host.mixed(with: dark ? .black : text, part(Mix.background))
            floating = host.mixed(with: .white, part(Mix.floating))
            // Where a theme's text is soft, more of it goes in, until small text is read.
            dim = (Int((part(Mix.dim) * 100).rounded())...Int((Mix.dimMost * 100).rounded())).lazy.map { host.mixed(with: text, Double($0) / 100) }
                .first { $0.contrast(with: host) >= Mix.dimContrast } ?? host.mixed(with: text, Mix.dimMost)
            faint = host.mixed(with: text, part(Mix.faint))
            line = host.mixed(with: text, part(Mix.line))
            fill = host.mixed(with: text, part(Mix.fill))
            row = text.opacity(part(Mix.row))
            rowHover = text.opacity(part(Mix.rowHover))
            picked = host.mixed(with: accent, part(Mix.picked))
            selection = s.selection.flatMap(Ink.init) ?? host.mixed(with: accent, part(Mix.selection))
            highlight = s.highlight.flatMap(Ink.init) ?? host.mixed(with: Ink(Mix.marker)!, part(Mix.highlight))
            let six = s.facets?.compactMap(Ink.init) ?? []
            facets = six.count == Facet.allCases.count ? six : nil
        }

        /// Of an icon. In a theme of one colour icons are dim, and the picked one takes the accent.
        public subscript(_ f: Facet, picked picked: Bool = false) -> Ink { facets?[f.rawValue] ?? (picked ? accent : dim) }
        /// What went wrong. A theme of one colour takes the standard one's: it has to be seen for what it is.
        public var error: Ink { facets == nil ? Colors(dark ? Theme.facets.dark : Theme.facets.light, dark: dark).ink(.coral) : ink(.coral) }
        /// Of a text on `ground(_:)`.
        public func ink(_ f: Facet) -> Ink { facets.map { $0[f.rawValue].mixed(with: text, dark ? Mix.facetInk.1 : Mix.facetInk.0) } ?? accent }
        /// Behind a callout.
        public func ground(_ f: Facet) -> Ink { facets.map { $0[f.rawValue].opacity(dark ? Mix.facetFill.1 : Mix.facetFill.0) } ?? fill }
    }

    /// A colour as numbers, sRGB.
    public struct Ink: Equatable, Sendable {
        public var r, g, b, a: Double

        public init(r: Double, g: Double, b: Double, a: Double = 1) { (self.r, self.g, self.b, self.a) = (r, g, b, a) }

        /// `#RRGGBB` or `RRGGBB`.
        public init?(_ hex: String) {
            let s = hex.hasPrefix("#") ? hex.dropFirst() : hex[...]
            guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
            self.init(r: Double(v >> 16 & 255) / 255, g: Double(v >> 8 & 255) / 255, b: Double(v & 255) / 255)
        }

        static let white = Ink(r: 1, g: 1, b: 1), black = Ink(r: 0, g: 0, b: 0)

        public func mixed(with o: Ink, _ part: Double) -> Ink { Ink(r: r + (o.r - r) * part, g: g + (o.g - g) * part, b: b + (o.b - b) * part, a: a) }
        public func opacity(_ a: Double) -> Ink { Ink(r: r, g: g, b: b, a: a) }

        /// From 1 to 21, as WCAG counts it, of the colours as they are shown. Neither is clear.
        public func contrast(with o: Ink) -> Double {
            func light(_ c: Ink) -> Double {
                func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
                let c = Ink(c.hex) ?? c
                return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
            }
            let (a, b) = (light(self), light(o))
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }

        /// `#RRGGBB`, and two more digits if it is clear.
        public var hex: String {
            func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
            let s = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
            return a < 1 ? s + String(format: "%02X", byte(a)) : s
        }
    }
}
