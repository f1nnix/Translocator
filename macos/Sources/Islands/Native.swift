// Colours, fonts and movements as the system's own types.

import SwiftUI

#if canImport(UIKit)
    import UIKit
    public typealias NativeColor = UIColor
    public typealias NativeFont = UIFont
#else
    import AppKit
    public typealias NativeColor = NSColor
    public typealias NativeFont = NSFont
#endif

extension Island.Ink {
    public var native: NativeColor { NativeColor(srgbRed: r, green: g, blue: b, alpha: a) }
    public var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}

#if canImport(UIKit)
    extension UIColor {
        fileprivate convenience init(srgbRed r: Double, green g: Double, blue b: Double, alpha a: Double) { self.init(red: r, green: g, blue: b, alpha: a) }
    }
#endif

extension Island.Theme {
    /// A colour that follows the light and the dark by itself: `theme.native(\.host)`.
    public func native(_ key: KeyPath<Island.Colors, Island.Ink>) -> NativeColor {
        native { $0[keyPath: key] }
    }

    public func color(_ key: KeyPath<Island.Colors, Island.Ink>) -> Color { Color(native(key)) }

    /// The same for a facet: `theme.native { $0.ink(.pink) }`.
    public func native(_ pick: (Island.Colors) -> Island.Ink) -> NativeColor {
        let light = pick(colors(dark: false)).native, dark = pick(colors(dark: true)).native
        #if canImport(UIKit)
            return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
        #else
            return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
        #endif
    }

    public func color(_ pick: (Island.Colors) -> Island.Ink) -> Color { Color(native(pick)) }
}

extension Island.Text {
    private var nativeWeight: NativeFont.Weight {
        switch weight {
        case 700: .bold
        case 600: .semibold
        case 500: .medium
        default: .regular
        }
    }

    /// The system's font at this role's size and weight. A theme with a serif
    /// changes only the text that is read, not the interface.
    public var native: NativeFont {
        switch self {
        case .code: .monospacedSystemFont(ofSize: size, weight: nativeWeight)
        case .number: .monospacedDigitSystemFont(ofSize: size, weight: nativeWeight)
        default: .systemFont(ofSize: size, weight: nativeWeight)
        }
    }

    public var font: Font { Font(native as CTFont) }
}

extension Animation {
    /// Everything that changes place or size.
    public static let islandMove = Animation.spring(duration: Island.Motion.move, bounce: 0)
    /// A shade under the pointer or the picked row.
    public static let islandShade = Animation.easeOut(duration: Island.Motion.shade)
    /// A colour, or one text for another.
    public static let islandFade = Animation.easeOut(duration: Island.Motion.fade)
    /// What floats comes.
    public static let islandAppear = Animation.easeOut(duration: Island.Motion.appear)
}

extension Island {
    /// Puts things in their new places with the spring; what is under way
    /// goes on from where it is. For AppKit and UIKit.
    @MainActor public static func move(_ body: @escaping () -> Void, done: (() -> Void)? = nil) {
        #if canImport(UIKit)
            UIView.animate(springDuration: Motion.move, bounce: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: body) { _ in done?() }
        #else
            NSAnimationContext.animate(.islandMove, changes: body, completion: done)
        #endif
    }
}
