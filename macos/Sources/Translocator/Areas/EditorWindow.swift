import AppKit
import Islands
import SwiftUI

/// A viewer / editor window (F3, F4), one per `Snapshot.editors`: the GPUI
/// shell's `crates/translocator/src/editor.rs`.
///
/// The store opens it when a new editor id appears; it closes itself when
/// the id leaves the snapshot. Every decision is the core's: ⌘W and the
/// close button send `Close` and the window stays (the core may ask about
/// unsaved changes first, through `close_prompt`, shown as a native alert);
/// ⌘S and the Save button send the text. The text view owns the live text,
/// loaded when `content_version` moves; the first edit after the core last
/// reported the file clean sends `Changed`.
struct EditorWindow: View {
    let id: UInt64
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var handle = CodeHandle()
    @State private var window = WindowGuard()
    @State private var chrome = WindowState()
    @State private var lines = 0
    /// `Changed` went to the core since it last said the file was clean.
    @State private var sentChanged = false
    @State private var prompting = false
    @State private var banner: EditorNotification?
    @State private var bannerTask: Task<Void, Never>?

    private var editor: EditorSnapshot? { store.snapshot.editors.first { $0.id == id } }

    var body: some View {
        let editor = editor
        let theme = Theme.shared.island
        VStack(spacing: 0) {
            if let editor {
                header(editor)
                if let notice = editor.notice { noticeBar(notice) }
                CodeView(
                    revision: editor.contentVersion,
                    text: { store.core.editorContent(id: id) },
                    language: editor.language,
                    editable: !editor.readonly,
                    palette: SyntaxPalette(Theme.shared.colors),
                    handle: handle,
                    onEdit: edited,
                    onLines: { lines = $0 },
                    takesFocus: true
                )
                footer(editor)
            } else {
                Color.clear
            }
        }
        .animation(Motion.move, value: editor?.notice)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .islandHost()
        .padding(Island.Window.gap)
        .background(theme.color(\.background))
        .overlay(alignment: .bottom) { bannerView }
        .background(WindowChrome(state: chrome))
        .ignoresSafeArea()
        .frame(minWidth: Island.Window.minWidth, minHeight: Island.Window.minHeight)
        .environment(\.island, theme)
        .tint(theme.color(\.accent))
        .followsMotionSetting()
        .navigationTitle(editor?.title ?? "Editor")
        .background(WindowBridge(windowGuard: window, onClose: requestClose, onKey: key))
        .onAppear {
            // A window restored from an earlier run has no editor behind it.
            if editor == nil { dismiss() }
        }
        .onChange(of: editor == nil) { _, gone in
            if gone, !window.close() { dismiss() }
        }
        .onChange(of: editor?.dirty) { _, dirty in
            if dirty != true { sentChanged = false }
        }
        .onChange(of: editor?.closePrompt, initial: true) { _, prompt in
            if let prompt {
                if !prompting { ask(prompt) }
            } else {
                prompting = false
            }
        }
        .onChange(of: editor?.notification?.seq, initial: false) { _, _ in
            if let note = editor?.notification { show(note) }
        }
        .onDisappear {
            bannerTask?.cancel()
            // Closed some other way (the app quits): the core lets it go.
            if store.snapshot.editors.contains(where: { $0.id == id }) {
                store.send(.editor(editor: id, input: .closed))
            }
        }
    }

    // ----- parts -------------------------------------------------------------

    private func header(_ editor: EditorSnapshot) -> some View {
        let room = chrome.room(at: Island.Window.gap)
        return Bar(room: room > 0 ? room + Island.Button.edge : Island.Row.text) {
            EditorName(editor: editor)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !editor.readonly {
                Button(editor.saveLabel, action: save)
                    .buttonStyle(.words)
                    .disabled(!editor.canSave)
                    .fixedSize()
                    .help(store.keys.label("save-file").map { "Save (\($0))" } ?? "Save")
            }
        }
        .animation(Motion.move, value: room)
    }

    private func noticeBar(_ notice: String) -> some View {
        NoticeBanner(text: notice).transition(.opacity)
    }

    private func footer(_ editor: EditorSnapshot) -> some View {
        EditorFoot(lines: lines, language: editor.language, hint: editor.hint)
    }

    private var bannerView: some View {
        ZStack {
            if let banner { ToastText(kind: banner.kind, message: banner.message).id(banner.seq) }
        }
        .padding(.bottom, Island.Toast.bottom)
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
    }

    // ----- what the user does ------------------------------------------------

    /// The first edit of an editable file makes it modified; only the core
    /// decides that.
    private func edited() {
        guard let editor, !editor.readonly, !editor.dirty, !sentChanged else { return }
        sentChanged = true
        store.send(.editor(editor: id, input: .changed))
    }

    private func save() {
        guard let editor, !editor.readonly else { return }
        store.send(.editor(editor: id, input: .save(text: handle.text)))
    }

    private func requestClose() {
        store.send(.editor(editor: id, input: .close))
    }

    /// ⌘S and ⌘W, as the key table has them.
    private func key(_ event: NSEvent) -> Bool {
        switch store.keys.target(for: event, in: [.editor]) {
        case .editor(key: .save):
            save()
            return true
        case .editor(key: .close):
            requestClose()
            return true
        default:
            return false
        }
    }

    /// The native "Save changes?" alert; the answer goes to the core.
    private func ask(_ prompt: ClosePrompt) {
        prompting = true
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = prompt.message
        alert.informativeText = prompt.detail
        for title in prompt.buttons { alert.addButton(withTitle: title) }
        if alert.buttons.count > 1 {
            alert.buttons[1].keyEquivalent = "d"
            alert.buttons[1].keyEquivalentModifierMask = .command
        }
        let answer: (NSApplication.ModalResponse) -> Void = { [store, handle, id] response in
            let choice: CloseChoice = switch response {
            case .alertFirstButtonReturn: .save(text: handle.text)
            case .alertSecondButtonReturn: .dontSave
            default: .cancel
            }
            store.send(.editor(editor: id, input: .closeAnswer(choice: choice)))
        }
        if let host = window.window {
            alert.beginSheetModal(for: host, completionHandler: answer)
        } else {
            answer(alert.runModal())
        }
    }

    private func show(_ note: EditorNotification) {
        withAnimation(Motion.appear) { banner = note }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: note.message])
        bannerTask?.cancel()
        let seconds: Double = note.kind == .error ? 6 : 2.5
        bannerTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { withAnimation(Motion.leave) { banner = nil } }
        }
    }
}

// MARK: - the parts

/// The file's name, and quietly where it is and what is special about it.
private struct EditorName: View {
    let editor: EditorSnapshot
    @Environment(\.island) private var theme

    var body: some View {
        let path = editor.fullPath as NSString
        HStack(spacing: 8) {
            Text(path.lastPathComponent)
                .islandText(.rowStrong)
                .foregroundStyle(theme.color(editor.elevated ? \.error : \.text))
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Text(notes(path.deletingLastPathComponent))
                .islandText(.small)
                .foregroundStyle(theme.color(\.dim))
                .truncationMode(.middle)
        }
        .lineLimit(1)
        .help(editor.fullPath)
        .allowsHitTesting(false)
        .animation(Motion.fade, value: editor.dirty)
    }

    private func notes(_ folder: String) -> String {
        ([folder] + [(editor.elevated, "as root"), (editor.readonly, "read-only"), (editor.dirty, "modified")]
            .compactMap { $0.0 ? $0.1 : nil }).joined(separator: "  ")
    }
}

/// One sentence over the text, moving it down.
private struct NoticeBanner: View {
    let text: String
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: Island.Icon.bar)).foregroundStyle(theme.color(\.dim))
            Text(text).islandText(.small).foregroundStyle(theme.color(\.text))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Island.Row.text)
        .padding(.vertical, Island.Base.cell)
        .background(theme.color(\.fill))
    }
}

private struct EditorFoot: View {
    let lines: Int
    let language, hint: String
    @Environment(\.island) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Text(lines == 1 ? "1 line" : "\(lines) lines")
            Text(language)
            Spacer(minLength: 8)
            Text(hint)
        }
        .font(Island.Text.caption.font.monospacedDigit())
        .foregroundStyle(theme.color(\.dim))
        .lineLimit(1)
        .padding(.horizontal, Island.Row.text)
        .frame(height: Island.Base.head)
    }
}

// MARK: - the window

/// Reaches the editor's `NSWindow`: its close button and the other ways to
/// close it ask the core instead (`windowShouldClose`), ⌘S / ⌘W are taken
/// before any menu sees them, and the window is not restored at launch.
struct WindowBridge: NSViewRepresentable {
    let windowGuard: WindowGuard
    let onClose: () -> Void
    let onKey: (NSEvent) -> Bool

    func makeNSView(context: Context) -> BridgeView {
        let view = BridgeView()
        view.onWindow = { [weak windowGuard] window in windowGuard?.attach(window) }
        return view
    }

    func updateNSView(_ view: BridgeView, context: Context) {
        windowGuard.onClose = onClose
        windowGuard.onKey = onKey
        if let window = view.window { windowGuard.attach(window) }
    }
}

final class BridgeView: NSView {
    var onWindow: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { onWindow?(window) }
    }
}

/// Stands in as the window's delegate, passing everything on to SwiftUI's
/// own but the question whether the window may close.
@MainActor
final class WindowGuard: NSObject, NSWindowDelegate {
    private(set) weak var window: NSWindow?
    nonisolated(unsafe) private weak var original: NSWindowDelegate?
    var onClose: () -> Void = {}
    var onKey: (NSEvent) -> Bool = { _ in false }
    private var closing = false
    private var monitor: Any?

    func attach(_ window: NSWindow) {
        if self.window !== window {
            self.window = window
            window.isRestorable = false
            if monitor == nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                    let handled = MainActor.assumeIsolated { self?.key(event) ?? false }
                    return handled ? nil : event
                }
            }
        }
        if window.delegate !== self {
            original = window.delegate
            window.delegate = self
        }
    }

    private func key(_ event: NSEvent) -> Bool {
        guard let window, event.window === window, window.attachedSheet == nil, !closing else { return false }
        return onKey(event)
    }

    /// Closes the window for good (the core let the editor go); false
    /// when there is no window yet.
    @discardableResult
    func close() -> Bool {
        guard let window else { return false }
        closing = true
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        window.close()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if closing { return original?.windowShouldClose?(sender) ?? true }
        onClose()
        return false
    }

    func windowWillClose(_ notification: Notification) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        original?.windowWillClose?(notification)
    }

    override nonisolated func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (original?.responds(to: selector) ?? false)
    }

    override nonisolated func forwardingTarget(for selector: Selector!) -> Any? {
        if let original, original.responds(to: selector) { return original }
        return super.forwardingTarget(for: selector)
    }
}
