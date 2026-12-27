import AppKit
import Islands
import Observation
import SwiftUI

/// What a view has to know of its window: whether it fills the screen, and
/// so whether the three buttons need their room.
@MainActor
@Observable
final class WindowState {
    fileprivate(set) var isFullScreen = false
    @ObservationIgnored fileprivate(set) weak var window: NSWindow?

    /// Kept free at the left of a bar that stands `x` from the window's edge.
    func room(at x: CGFloat) -> CGFloat {
        isFullScreen ? 0 : max(0, Island.Window.lightsRoom - x)
    }
}

/// Makes the window an Islands one: no title and no toolbar, the theme's
/// background, and its three buttons in line with the buttons of the bars.
struct WindowChrome: NSViewRepresentable {
    let state: WindowState
    var background = Theme.shared.colors.background

    func makeNSView(context: Context) -> ChromeView { ChromeView(state) }

    func updateNSView(_ view: ChromeView, context: Context) {
        view.background = background
        view.window?.backgroundColor = background
    }
}

final class ChromeView: NSView {
    private let state: WindowState
    private var observers: [NSObjectProtocol] = []
    private var placing = false
    private var settling = false
    /// From one button to the next, as the system had them.
    private var step: CGFloat?
    var background = NSColor.windowBackgroundColor

    init(_ state: WindowState) {
        self.state = state
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        guard let window else { return }
        state.window = window
        state.isFullScreen = window.styleMask.contains(.fullScreen)
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = false
        window.backgroundColor = background
        let center = NotificationCenter.default
        func on(_ name: Notification.Name, _ object: AnyObject, _ body: @escaping @MainActor () -> Void) {
            observers.append(center.addObserver(forName: name, object: object, queue: nil) { _ in
                MainActor.assumeIsolated(body)
            })
        }
        for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            on(name, window) { [weak self] in self?.placeButtons() }
        }
        on(NSWindow.willEnterFullScreenNotification, window) { [weak self] in
            withAnimation(Motion.move) { self?.state.isFullScreen = true }
        }
        on(NSWindow.willExitFullScreenNotification, window) { [weak self] in
            withAnimation(Motion.move) { self?.state.isFullScreen = false }
        }
        on(NSWindow.didExitFullScreenNotification, window) { [weak self] in self?.placeButtons() }
        // The system puts them back whenever it lays its title bar out, as
        // on a new title: any of these moving says so.
        let buttons = [.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        let bar = buttons.first?.superview
        for view in buttons + [bar, bar?.superview].compactMap({ $0 }) {
            view.postsFrameChangedNotifications = true
            on(NSView.frameDidChangeNotification, view) { [weak self] in self?.buttonsMoved() }
        }
        placeButtons()
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.placeButtons() } }
    }

    /// At once, and again when the system is through with all of them.
    private func buttonsMoved() {
        guard !placing else { return }
        placeButtons()
        guard !settling else { return }
        settling = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.settling = false
                self?.placeButtons()
            }
        }
    }

    private func placeButtons() {
        guard let window, !placing, !window.styleMask.contains(.fullScreen) else { return }
        let buttons = [.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        guard buttons.count == 3, let bar = buttons[0].superview, let box = bar.superview, let whole = box.superview else { return }
        placing = true
        defer { placing = false }
        // The box they are in grows with them, or their lower part would
        // take no clicks.
        let middle = Island.Window.lightsCenter
        let frame = NSRect(x: box.frame.minX, y: whole.bounds.height - 2 * middle, width: box.frame.width, height: 2 * middle)
        if box.frame != frame { box.frame = frame }
        if bar.frame != box.bounds { bar.frame = box.bounds }
        let step = step ?? buttons[1].frame.midX - buttons[0].frame.midX
        self.step = step
        for (ix, button) in buttons.enumerated() {
            let size = button.frame.size
            let origin = NSPoint(x: middle + CGFloat(ix) * step - size.width / 2, y: middle - size.height / 2)
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
        }
    }
}

/// The empty part of a bar: it drags the window, and two clicks on it do
/// what the system is set to do with a title bar.
struct WindowGrip: NSViewRepresentable {
    func makeNSView(context: Context) -> GripView { GripView() }
    func updateNSView(_ view: GripView, context: Context) {}
}

final class GripView: NSView {
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        guard event.clickCount == 2 else { return window.performDrag(with: event) }
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": window.performMiniaturize(nil)
        case "None": break
        default: window.performZoom(nil)
        }
    }
}

/// A line between two panels, or the gap between two islands: it catches
/// the pointer over 9 and moves with it, without a spring.
struct Splitter: NSViewRepresentable {
    /// The value dragged, when the drag begins.
    let value: () -> CGFloat
    let drag: (CGFloat) -> Void
    var reset: () -> Void = {}

    func makeNSView(context: Context) -> SplitterView { SplitterView() }

    func updateNSView(_ view: SplitterView, context: Context) {
        (view.value, view.drag, view.reset) = (value, drag, reset)
    }
}

final class SplitterView: NSView {
    var value: () -> CGFloat = { 0 }
    var drag: (CGFloat) -> Void = { _ in }
    var reset: () -> Void = {}
    private var start: (x: CGFloat, value: CGFloat)?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { return reset() }
        start = (event.locationInWindow.x, value())
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        drag(start.value + event.locationInWindow.x - start.x)
    }

    override func mouseUp(with event: NSEvent) { start = nil }
}
