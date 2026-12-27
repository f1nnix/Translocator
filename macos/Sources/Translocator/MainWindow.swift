import AppKit
import Islands
import SwiftUI

/// The main window: the places on the background, and on the host the two
/// panes, the jobs, and under them the console, the command line and the
/// function keys. Over it all float the dialogs, the palette and the toast.
/// In zen mode there is one pane on it, and what was called for.
struct MainWindow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var chrome = WindowState()

    var body: some View {
        let theme = Theme.shared.island
        GeometryReader { geo in
            // Quick look needs the place of the other pane.
            let only = store.window.zen && store.snapshot.quickLook == nil ? store.snapshot.active : nil
            let plan = WindowPlan(geo.size, model: store.window, jobs: store.snapshot.jobsOpen, only: only)
            ZStack(alignment: .topLeading) {
                theme.color(\.background)
                Sidebar()
                    .frame(width: plan.sidebarWidth, height: plan.host.height)
                    .offset(x: plan.sidebarShown ? Island.Window.gap : -plan.sidebarWidth - Island.Window.gap, y: Island.Window.gap)
                    .opacity(plan.sidebarShown ? 1 : 0)
                    .allowsHitTesting(plan.sidebarShown)
                    .accessibilityHidden(!plan.sidebarShown)
                HostIsland(plan: plan)
                    .environment(\.sidebarFits, geo.size.width > Island.Window.sidebarNeeds)
                    .frame(width: plan.host.width, height: plan.host.height)
                    .islandHost()
                    .offset(x: plan.host.minX, y: plan.host.minY)
                if plan.sidebarShown {
                    Splitter(value: { store.window.sidebarWidth }, drag: { width in
                        store.window.sidebarWidth = min(max(width, Island.Window.sidebarMin), Island.Window.sidebarMax)
                    }, reset: {
                        withAnimation(Motion.move) { store.window.sidebarWidth = Island.Window.sidebar }
                    })
                    .frame(width: Island.Window.splitter, height: max(plan.host.height - Island.Window.bar, 0))
                    .offset(x: plan.host.minX - Island.Window.splitter, y: plan.host.minY + Island.Window.bar)
                }
            }
            .accessibilityHidden(store.isCovered)
            .animation(Motion.move, value: plan.sidebarShown)
            .animation(Motion.move, value: plan.jobsShown)
            .animation(Motion.move, value: plan.only)
            .overlay(alignment: .bottom) { ToastView() }
            .overlay { Cards(size: geo.size) }
        }
        .background(WindowChrome(state: chrome))
        .ignoresSafeArea()
        .frame(minWidth: Island.Window.minWidth, minHeight: Island.Window.minHeight)
        .environment(chrome)
        .environment(\.island, theme)
        .tint(theme.color(\.accent))
        .followsMotionSetting()
        .navigationTitle(store.snapshot.title)
        .onAppear {
            store.openSettingsAction = { [chrome] in
                chrome.window?.makeKeyAndOrderFront(nil)
                store.window.settings = store.window.settings ?? .general
            }
            store.openEditorAction = { id in openWindow(id: "editor", value: id) }
        }
    }
}

/// The one card all panels are in.
private struct HostIsland: View {
    let plan: WindowPlan
    @Environment(AppStore.self) private var store
    @Environment(WindowState.self) private var chrome

    var body: some View {
        let zen = store.window.zen
        let commandLine = !zen || store.window.commandLine || store.snapshot.consoleShown
        let foot = commandLine || store.snapshot.running > 0 && !store.snapshot.jobsOpen
        VStack(spacing: 0) {
            panes
            VStack(spacing: 0) {
                if foot { Line().transition(.opacity) }
                if store.snapshot.consoleShown {
                    ConsoleView(text: store.consoleText)
                        .frame(height: min(200, plan.host.height * 0.35))
                        .transition(.opacity)
                    Line()
                }
                if commandLine { CommandLineBar().transition(.opacity) }
                JobsStrip()
                if !zen { FunctionBar().transition(.opacity) }
            }
            .animation(Motion.move, value: store.snapshot.consoleShown)
        }
        .animation(Motion.move, value: store.snapshot.consoleShown)
        .animation(Motion.move, value: commandLine)
        .animation(Motion.move, value: foot)
        .animation(Motion.move, value: zen)
    }

    private var panes: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                side(.left).frame(width: plan.left)
                Line(direction: .down)
                side(.right).frame(width: plan.right)
            }
            .offset(x: plan.shift)
            .frame(width: plan.panes, alignment: .leading)
            .clipped()
            if plan.jobsShown, !plan.jobsOver { jobs }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .topLeading) {
            if plan.only == nil {
                Splitter(value: { plan.left }, drag: { left in
                    store.window.split = min(max(left / max(plan.left + plan.right, 1), 0.1), 0.9)
                }, reset: {
                    withAnimation(Motion.move) { store.window.split = 0.5 }
                })
                .frame(width: Island.Window.splitter)
                .padding(.top, Island.Window.bar)
                .offset(x: plan.left + (Island.Stroke.line - Island.Window.splitter) / 2)
            }
        }
        .overlay(alignment: .trailing) {
            if plan.jobsShown, plan.jobsOver { jobs }
        }
        .clipped()
    }

    private var jobs: some View {
        JobsPanel()
            .frame(width: Island.Window.inspector)
            .transition(.move(edge: .trailing))
    }

    /// A side's files, or the preview when quick look is on and the
    /// keyboard is on the other side.
    private func side(_ side: Side) -> some View {
        let away = plan.only != nil && plan.only != side
        return ZStack {
            if let preview = store.snapshot.quickLook, preview.side == side {
                QuickLookView(preview: preview, room: room(side)).transition(.opacity)
            } else {
                PaneView(side: side, room: room(side)).transition(.opacity)
            }
        }
        .animation(Motion.fade, value: store.snapshot.quickLook?.side == side)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .geometryGroup()
        .opacity(away ? 0 : 1)
        .allowsHitTesting(!away)
        .accessibilityHidden(away)
    }

    /// Of the window's buttons, which the left pane comes under, and the
    /// right one too when it is the only one.
    private func room(_ side: Side) -> CGFloat {
        guard side == .left || plan.only != nil, !plan.sidebarShown else { return 0 }
        let room = chrome.room(at: plan.host.minX)
        return room > 0 ? room + Island.Button.edge : 0
    }
}

/// What happened where it can't be seen: one at a time, and it goes by
/// itself. An error is said in full, in up to three lines.
struct ToastView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        ZStack {
            if let toast = store.toast {
                ToastText(kind: toast.kind, message: toast.message).id(toast.id)
            }
        }
        .padding(.bottom, Island.Toast.bottom)
        .padding(.horizontal, 20)
        .animation(Motion.appear, value: store.toast)
        .allowsHitTesting(false)
    }
}

struct ToastText: View {
    let kind: ToastKind
    let message: String
    @Environment(\.island) private var theme

    var body: some View {
        Text(message)
            .islandText(.small)
            .foregroundStyle(theme.color(kind == .error ? \.error : \.text))
            .lineLimit(kind == .error ? 3 : 1)
            .truncationMode(.middle)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Island.Toast.pad)
            .padding(.vertical, 9)
            .islandFloating()
            .frame(maxWidth: Island.Toast.max)
            .transition(.asymmetric(insertion: .opacity.animation(Motion.appear), removal: .opacity.animation(Motion.leave)))
            .accessibilityAddTraits(.updatesFrequently)
    }
}
