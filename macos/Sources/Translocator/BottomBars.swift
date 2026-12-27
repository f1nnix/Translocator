import AppKit
import Islands
import SwiftUI

/// The command line: the prompt, the field, and the console's button.
struct CommandLineBar: View {
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme
    @FocusState private var focused: Bool

    private static let font = Font.system(size: Island.Text.small.size, design: .monospaced)

    var body: some View {
        @Bindable var window = store.window
        HStack(spacing: 8) {
            Text(store.snapshot.prompt)
                .font(Self.font)
                .foregroundStyle(theme.color(store.snapshot.promptElevated ? \.error : \.dim))
                .lineLimit(1)
                .truncationMode(.head)
                .frame(maxWidth: 420, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("Prompt \(store.snapshot.prompt)")
            TextField("Run a command in this folder", text: $window.commandText, prompt: prompt)
                .textFieldStyle(.plain)
                .font(Self.font)
                .foregroundStyle(theme.color(\.text))
                .focused($focused)
                .disabled(store.isCovered)
                .onSubmit { store.send(.commandLine(input: .run(text: window.commandText))) }
                .onExitCommand {
                    // The command line's own keys: Escape goes back to the list.
                    if case .command(let command)? = store.keys.target(spelling: "escape", in: .commandLine) {
                        store.command(command)
                    }
                }
                .accessibilityLabel("Command line")
            IconButton(store.snapshot.consoleShown ? "Hide the console" : "Show the console", "apple.terminal",
                       key: store.keys.label("toggle-console"), isOn: store.snapshot.consoleShown) {
                store.command(.toggleConsole)
            }
        }
        .padding(.leading, Island.Row.text)
        .padding(.trailing, Island.Button.edge)
        .frame(height: Island.Row.foot)
        // Called for in zen mode, it comes with the keyboard in it.
        .onAppear { if window.commandLine { focused = true } }
        .onChange(of: store.commandLineFocus) { focused = true }
        .onChange(of: focused) { if focused { window.commandLine = true } }
        .onChange(of: store.snapshot.cmdlineClears) { window.commandText = "" }
    }

    private var prompt: Text {
        Text("Run a command in this folder").foregroundStyle(theme.color(\.faint))
    }
}

/// What the command line printed: read-only, monospaced, kept scrolled to
/// the end.
struct ConsoleView: NSViewRepresentable {
    let text: String
    /// Read here so that a change of theme redraws it.
    var colors = Theme.shared.colors

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        if let view = scroll.documentView as? NSTextView {
            view.drawsBackground = false
            view.isEditable = false
            view.isSelectable = true
            view.isRichText = false
            view.font = .monospacedSystemFont(ofSize: Island.Text.small.size, weight: .regular)
            view.textContainerInset = NSSize(width: Island.Row.text - 5, height: Island.Page.blockY)
            view.setAccessibilityLabel("Console")
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        if view.textColor != colors.text { view.textColor = colors.text }
        guard view.string != text else { return }
        view.string = text
        view.scrollToEndOfDocument(nil)
    }
}

/// The first running job under the panes, with the count of the others.
struct JobsStrip: View {
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        let running = store.snapshot.jobs.filter { $0.state == .running }
        ZStack {
            // The panel of the jobs says the same, and more.
            if let job = running.first, !store.snapshot.jobsOpen {
                HStack(spacing: 12) {
                    Text(job.title)
                        .foregroundStyle(theme.color(\.text))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 260, alignment: .leading)
                    ProgressLine(fraction: job.fraction.map(Double.init))
                    Text(job.short).font(Island.Text.number.font).foregroundStyle(theme.color(\.dim)).fixedSize()
                    if running.count > 1 {
                        Button("\(running.count - 1) more") { store.command(.toggleJobs) }
                            .buttonStyle(.words)
                            .focusable(false)
                    }
                    IconButton("Cancel \(job.title)", "xmark") { store.send(.jobs(input: .cancel(job: job.id))) }
                }
                .islandText(.small)
                .padding(.leading, Island.Row.text)
                .padding(.trailing, Island.Button.edge)
                .frame(height: Island.Row.foot)
                .transition(.opacity)
            }
        }
        .animation(Motion.move, value: running.isEmpty || store.snapshot.jobsOpen)
    }
}

/// Every job, the newest first (⌘J): the panel at the right.
struct JobsPanel: View {
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        let jobs = store.snapshot.jobs
        let finished = jobs.contains { $0.state != .running }
        VStack(spacing: 0) {
            Bar {
                Text("Jobs")
                    .islandText(.rowStrong)
                    .foregroundStyle(theme.color(\.text))
                    .padding(.leading, Island.Row.text - Island.Button.edge)
                    .allowsHitTesting(false)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("Clear finished") { store.send(.jobs(input: .clearFinished)) }
                    .buttonStyle(.words)
                    .focusable(false)
                    .opacity(finished ? 1 : 0)
                    .disabled(!finished)
                    .animation(Motion.fade, value: finished)
            }
            if jobs.isEmpty {
                EmptyNote("Copies, moves and deletions run here")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(jobs.reversed(), id: \.id) { job in
                            JobRow(job: job).transition(.opacity)
                        }
                    }
                    .animation(Motion.move, value: jobs.map(\.id))
                }
                .frame(maxHeight: .infinity)
            }
        }
        .background(theme.color(\.host))
        .overlay(alignment: .leading) { Line(direction: .down) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jobs")
    }
}

private struct JobRow: View {
    let job: JobSnapshot
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme

    var body: some View {
        let running = job.state == .running
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(job.title)
                    .islandText(.rowStrong)
                    .foregroundStyle(theme.color(\.text))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(job.title)
                Spacer(minLength: 0)
                if running {
                    IconButton("Cancel \(job.title)", "xmark") { store.send(.jobs(input: .cancel(job: job.id))) }
                        .padding(.vertical, -5)
                        .transition(.opacity)
                }
            }
            if running {
                ProgressLine(fraction: job.fraction.map(Double.init)).transition(.opacity)
            }
            Text(job.detail)
                .foregroundStyle(theme.color(job.state == .failed ? \.error : \.dim))
                .lineLimit(job.state == .failed ? 6 : 2)
                .textSelection(.enabled)
            if running, !job.current.isEmpty {
                Text(job.current).foregroundStyle(theme.color(\.dim)).lineLimit(1).truncationMode(.middle)
            }
        }
        .islandText(.small)
        .animation(Motion.move, value: running)
        .padding(.leading, Island.Row.text)
        .padding(.trailing, Island.Button.edge)
        .padding(.vertical, Island.Row.firstTop)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// F2…F9 with the keys they answer to now. Where they don't fit the names
/// stay, and in the narrowest window neither does.
struct FunctionBar: View {
    @Environment(AppStore.self) private var store

    private static let keys: [(String, String, Command)] = [
        ("rename-file", "Rename", .renameFile),
        ("view-file", "View", .viewFile),
        ("edit-file", "Edit", .editFile),
        ("copy-files", "Copy", .copyFiles),
        ("move-files", "Move", .moveFiles),
        ("new-folder", "New Folder", .newFolder),
        ("trash-files", "Delete", .trashFiles),
        ("focus-command-line", "Command", .focusCommandLine),
    ]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(keys: true)
            row(keys: false)
            Color.clear.frame(height: 0)
        }
        .padding(.horizontal, Island.Row.inset)
        .padding(.bottom, Island.Row.inset)
    }

    private func row(keys: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Self.keys, id: \.0) { id, label, command in
                FunctionButton(label: label, key: store.keys.label(id), showsKey: keys) { store.command(command) }
            }
        }
    }
}

private struct FunctionButton: View {
    let label: String
    let key: String?
    let showsKey: Bool
    let action: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if showsKey, let key { Text(key).islandText(.caption).foregroundStyle(theme.color(\.dim)) }
                Text(label).islandText(.small).foregroundStyle(theme.color(\.text))
            }
            .fixedSize()
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: Island.Button.height)
            .background(over ? theme.color(\.row) : .clear, in: .rect(cornerRadius: Island.Radius.control, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { over = $0 }
        .animation(Motion.shade, value: over)
        .accessibilityLabel(key.map { "\(label), \($0)" } ?? label)
    }
}
