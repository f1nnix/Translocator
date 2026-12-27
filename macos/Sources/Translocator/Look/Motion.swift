import AppKit
import Islands
import Observation
import SwiftUI

/// How much moves. Of this Mac's shell alone, so it is kept in the user
/// defaults and not in the core's settings.
@MainActor
@Observable
final class Motion {
    enum Mode: String, CaseIterable {
        case always, system, never

        var title: String {
            switch self {
            case .always: "Always"
            case .system: "As in the system"
            case .never: "Off"
            }
        }
    }

    static let shared = Motion()
    private static let key = "motion"

    var mode: Mode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Motion.key) }
    }

    private init() {
        mode = UserDefaults.standard.string(forKey: Motion.key).flatMap(Mode.init) ?? .always
    }

    /// Things go to their new places instead of being there at once.
    var moves: Bool {
        switch mode {
        case .always: true
        case .system: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        case .never: false
        }
    }

    /// Shades and colours fade.
    var fades: Bool { mode != .never }

    static var move: Animation? { shared.moves ? .islandMove : nil }
    static var shade: Animation? { shared.fades ? .islandShade : nil }
    static var fade: Animation? { shared.fades ? .islandFade : nil }
    static var appear: Animation? { shared.fades ? .islandAppear : nil }
    static var leave: Animation? { shared.fades ? .easeOut(duration: Island.Motion.leave) : nil }
}

extension AnyTransition {
    /// What floats: from 6 higher and a little smaller; it goes with a fade.
    @MainActor static var floating: AnyTransition {
        let step: AnyTransition = Motion.shared.moves
            ? .opacity.combined(with: .offset(y: -6)).combined(with: .scale(scale: 0.985))
            : .opacity
        return .asymmetric(insertion: step.animation(Motion.appear), removal: .opacity.animation(Motion.fade))
    }
}

extension View {
    /// Turns every animation below off when the setting says so, the
    /// Islands package's own included.
    func followsMotionSetting() -> some View { modifier(FollowsMotion()) }
}

private struct FollowsMotion: ViewModifier {
    func body(content: Content) -> some View {
        let fades = Motion.shared.fades
        content.transaction { transaction in
            if !fades { transaction.animation = nil }
        }
    }
}

/// The shade under the cursor of a list or a grid: one layer that goes from
/// row to row. It lies over the rows, so that its line is seen on a marked
/// one too; its ground is almost clear.
@MainActor
final class CursorShade {
    private let layer = CALayer()
    private weak var view: NSView?

    init() {
        layer.cornerRadius = Island.Radius.row
        layer.cornerCurve = .continuous
        layer.zPosition = 1
        layer.isHidden = true
        layer.actions = ["position": NSNull(), "bounds": NSNull(), "hidden": NSNull(), "contents": NSNull()]
    }

    func attach(to view: NSView) {
        view.wantsLayer = true
        self.view = view
        view.layer?.addSublayer(layer)
    }

    /// Puts it on `rect`. Movements add up: a key held down gives one even
    /// motion, and the shade is never waited for.
    func place(_ rect: CGRect?, moving: Bool) {
        guard let view, let root = view.layer else { return }
        if layer.superlayer !== root { root.addSublayer(layer) }
        guard let rect, !rect.isEmpty else {
            layer.isHidden = true
            return
        }
        let old = layer.position
        let wasHidden = layer.isHidden
        layer.isHidden = false
        layer.bounds = CGRect(origin: .zero, size: rect.size)
        let new = CGPoint(x: rect.midX, y: rect.midY)
        layer.position = new
        // A long way, to the other end of a list, is a jump.
        let far = abs(new.y - old.y) > max(view.visibleRect.height, 1)
        guard moving, !wasHidden, !far, old != new, Motion.shared.moves else { return }
        let animation = CASpringAnimation(perceptualDuration: Island.Motion.move, bounce: 0)
        animation.keyPath = "position"
        animation.isAdditive = true
        animation.fromValue = NSValue(point: CGPoint(x: old.x - new.x, y: old.y - new.y))
        animation.toValue = NSValue(point: .zero)
        layer.add(animation, forKey: nil)
    }

    /// With the keyboard in the list it has the accent's line round it.
    func paint(_ shades: Shades, focused: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(Motion.shared.fades ? Island.Motion.fade : 0)
        layer.backgroundColor = shades.row.cgColor
        layer.borderColor = (focused ? shades.accent : shades.accent.withAlphaComponent(0)).cgColor
        layer.borderWidth = Island.Stroke.check
        CATransaction.commit()
    }
}
