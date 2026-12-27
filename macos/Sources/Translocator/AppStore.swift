import AppKit
import Islands
import Observation
import SwiftUI

/// A line at the foot of the main window, there for a moment.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let kind: ToastKind
    let message: String
}

/// The app's one piece of state: the running core and its latest snapshot.
///
/// Every decision is the core's. The store sends inputs, takes in snapshots
/// when the core says something changed, and carries out the one-shot
/// requests a snapshot holds (where the keyboard goes, the locations menu,
/// the settings window). The panes are kept as separate properties so that
/// a job's progress does not invalidate the file lists.
@MainActor
@Observable
final class AppStore {
    static let shared = AppStore()

    @ObservationIgnored let core: Core
    @ObservationIgnored private let bridge = HostBridge()

    /// The latest snapshot (the panes are also in `left` and `right`).
    private(set) var snapshot: Snapshot
    private(set) var left: PaneSnapshot
    private(set) var right: PaneSnapshot
    /// The key table with the user's keys, and lookups built from it.
    private(set) var keys: KeyMap
    private(set) var consoleText = ""
    /// One at a time: the latest.
    private(set) var toast: Toast?
    /// The pane whose list has the keyboard, if any.
    var focusedPane: Side?
    /// Bumped to put the keyboard in the command line.
    private(set) var commandLineFocus = 0
    /// What of the window is not the core's.
    let window = WindowModel()

    /// A dialog, the palette or the settings lie over the window: what is
    /// under them takes no keys and no keyboard.
    var isCovered: Bool {
        !snapshot.dialogs.isEmpty || window.palette || window.settings != nil
    }

    /// The file lists, for focus and the keyboard locations menu.
    @ObservationIgnored private var tables: [Side: WeakTable] = [:]
    /// Set by the main window: SwiftUI's own actions, which only a view gets.
    @ObservationIgnored var openSettingsAction: (() -> Void)?
    @ObservationIgnored var openEditorAction: ((UInt64) -> Void)?
    @ObservationIgnored private var seen = Seen()
    /// Where the core wants the keyboard once the window is free again.
    @ObservationIgnored private var laterFocus: FocusTarget?
    @ObservationIgnored private var openEditors: Set<UInt64> = []
    @ObservationIgnored private var beforeZen = (jobs: false, console: false)

    private struct Seen {
        var focus: UInt64 = 0
        var locations: [Side: UInt64] = [:]
        var settings: UInt64 = 0
        var console: UInt64 = 0
        var appearance: AppearanceMode?
    }

    private init() {
        let core = Core.start(host: bridge)
        self.core = core
        let first = core.snapshot()
        snapshot = first
        left = first.left
        right = first.right
        keys = KeyMap(core.keyTable())
        seen.settings = first.settingsRequests
        bridge.store = self
        apply(first, initial: true)
    }

    func pane(_ side: Side) -> PaneSnapshot {
        side == .left ? left : right
    }

    // ----- input ----------------------------------------------------------

    func send(_ input: Input) {
        core.send(input: input)
    }

    /// A command acting on the active pane (or the window).
    func command(_ command: Command) {
        send(.command(command: command))
    }

    /// A command for `side`: the core acts on the active pane, so the side
    /// is made active first. A pane's menu can be used while the keyboard
    /// is in the other one.
    func command(_ command: Command, on side: Side) {
        if snapshot.active != side {
            send(.focus(side: side))
        }
        send(.command(command: command))
    }

    func pane(_ side: Side, _ input: PaneInput) {
        send(.pane(side: side, input: input))
    }

    func dialog(_ id: UInt64, _ input: DialogInput) {
        send(.dialog(id: id, input: input))
    }

    // ----- what the core sends ------------------------------------------

    func refresh() {
        let next = core.snapshot()
        guard next != snapshot else { return }
        apply(next, initial: false)
    }

    private func apply(_ next: Snapshot, initial: Bool) {
        let old = snapshot
        let wasCovered = isCovered
        if initial || next.settings.keysVersion != old.settings.keysVersion {
            keys = KeyMap(core.keyTable())
        }
        if initial || next.consoleVersion != seen.console {
            seen.console = next.consoleVersion
            consoleText = core.consoleText()
        }
        snapshot = next
        if next.left != left { left = next.left }
        if next.right != right { right = next.right }

        let mode = next.settings.appearance.mode
        if seen.appearance != mode {
            seen.appearance = mode
            switch mode {
            case .system: NSApp?.appearance = nil
            case .light: NSApp?.appearance = NSAppearance(named: .aqua)
            case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
            }
        }

        if let request = next.focusRequest, request.serial != seen.focus {
            seen.focus = request.serial
            if wasCovered || isCovered {
                laterFocus = request.target
            } else {
                giveFocus(request.target)
            }
        }
        // A folder opened in the other pane brings it in, and in zen mode the
        // one with the keyboard would be out of sight.
        if window.zen, old.active != next.active, focusedPane == old.active, !isCovered {
            giveFocus(.pane(side: next.active))
        }
        if let request = next.locationsRequest, request.serial != seen.locations[request.side] {
            seen.locations[request.side] = request.serial
            // After the layout pass, so the menu is built from this snapshot.
            // In zen mode the other pane has to come first.
            let side = request.side
            let wait = window.zen && old.active != side ? Island.Motion.move + Island.Motion.fade : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                MainActor.assumeIsolated { self.tables[side]?.table?.popUpLocations() }
            }
        }
        if next.settingsRequests != seen.settings {
            seen.settings = next.settingsRequests
            openSettingsAction?()
        }
        let editors = Set(next.editors.map(\.id))
        for id in editors.subtracting(openEditors) {
            openEditorAction?(id)
        }
        openEditors = editors
    }

    private func giveFocus(_ target: FocusTarget) {
        switch target {
        case .pane(let side): tables[side]?.table?.takeFocus()
        case .commandLine:
            window.commandLine = true
            commandLineFocus += 1
        }
    }

    /// The last thing that lay over the window is gone: the keyboard goes
    /// where the core asked meanwhile, or back to where it was.
    func uncovered(_ last: NSView?) {
        if let target = laterFocus {
            laterFocus = nil
            giveFocus(target)
        } else if let last, let window = last.window, last.acceptsFirstResponder {
            window.makeFirstResponder(last)
        } else {
            giveFocus(.pane(side: snapshot.active))
        }
    }

    func perform(_ event: HostEvent) {
        switch event {
        case .toast(let kind, let message):
            let toast = Toast(kind: kind, message: message)
            self.toast = toast
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
            let seconds: Double = kind == .error ? 6 : 3.5
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                MainActor.assumeIsolated { if self.toast?.id == toast.id { self.toast = nil } }
            }
        case .clipboard(let text):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        case .open(let path):
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .reveal(let path):
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        case .openURL(let url):
            if let url = URL(string: url) { NSWorkspace.shared.open(url) }
        case .quit:
            NSApp.terminate(nil)
        }
    }

    // ----- zen mode ---------------------------------------------------------

    /// The jobs and the console are the core's: they are closed for zen
    /// mode, and what was open before it is opened again.
    func toggleZen() {
        let entering = !window.zen
        let (jobs, console) = (snapshot.jobsOpen, snapshot.consoleShown)
        if entering {
            beforeZen = (jobs, console)
            if jobs { command(.toggleJobs) }
            if console { command(.toggleConsole) }
        } else {
            if beforeZen.jobs, !jobs { command(.toggleJobs) }
            if beforeZen.console, !console { command(.toggleConsole) }
        }
        withAnimation(Motion.move) { window.zen = entering }
        // The keyboard may have been in what is gone.
        if entering, focusedPane != snapshot.active, !isCovered { giveFocus(.pane(side: snapshot.active)) }
    }

    // ----- the file lists ---------------------------------------------------

    /// The view of `side` that takes the keyboard. The latest one made
    /// wins: switching a pane's view makes a new one.
    func register(_ view: any PaneFocusable, for side: Side) {
        tables[side] = WeakTable(table: view)
    }

    func table(_ side: Side) -> (any PaneFocusable)? {
        tables[side]?.table
    }

    /// The pane list with the keyboard changed (nil: something else has it).
    func listFocusChanged(_ side: Side, focused: Bool) {
        if focused {
            focusedPane = side
            if window.commandLine { window.commandLine = false }
            if snapshot.active != side { send(.focus(side: side)) }
        } else if focusedPane == side {
            // A view that goes says so after the one in its place has it.
            if let view = tables[side]?.table as? NSView, let window = view.window, window.isKeyWindow,
               window.firstResponder === view { return }
            focusedPane = nil
        }
    }

    /// Whether menu commands of a context can fire now: those of the file
    /// list only while it has the keyboard (so a text field keeps its
    /// keys), those of the window while nothing lies over it.
    func enabled(_ context: KeyContext) -> Bool {
        switch context {
        case .pane: return focusedPane != nil && !isCovered
        case .workspace, .commandLine: return !isCovered
        case .editor, .global: return true
        }
    }

    /// The Edit menu's Cut, Copy, Paste and Select All: files in the list,
    /// text everywhere else.
    func editAction(_ command: Command, selector: Selector) {
        if focusedPane != nil && !isCovered {
            self.command(command)
        } else {
            NSApp.sendAction(selector, to: nil, from: nil)
        }
    }

    /// One of the shell's own shortcuts as a label, unless the person gave
    /// its keys to a command of the core.
    func freeKey(_ key: ShellKeys.Key) -> String? {
        keys.isBound(key.canonical) ? nil : key.pretty
    }

    func shutdown() {
        core.shutdown()
    }
}

private struct WeakTable {
    weak var table: (any PaneFocusable)?
}
