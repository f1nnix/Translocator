import AppKit
import SwiftUI

struct TranslocatorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let store = AppStore.shared

    var body: some Scene {
        Window("Translocator", id: "main") {
            MainWindow()
                .environment(store)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        // Opens at launch even when the system has saved state for this
        // bundle id with no window of this scene in it.
        .defaultLaunchBehavior(.presented)
        .commands { AppCommands(store: store) }

        WindowGroup("Editor", id: "editor", for: UInt64.self) { $id in
            if let id {
                EditorWindow(id: id).environment(store)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 960, height: 720)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Lets the core write the settings and bookmarks and close its
    /// connections before the process goes.
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppStore.shared.shutdown() }
    }
}
