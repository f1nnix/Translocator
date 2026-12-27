import AppKit
import Islands
import Observation
import SwiftUI

/// What of the main window is this shell's own and not the core's: the
/// sidebar, where the panes are divided, the palette and the settings.
@MainActor
@Observable
final class WindowModel {
    /// Asked for by the person. A window too narrow hides it all the same,
    /// and it comes back with the room.
    var sidebar: Bool {
        didSet { UserDefaults.standard.set(!sidebar, forKey: "sidebarHidden") }
    }
    var sidebarWidth: CGFloat {
        didSet { UserDefaults.standard.set(Double(sidebarWidth), forKey: "sidebarWidth") }
    }
    /// The left pane's part of the two.
    var split: CGFloat {
        didSet { UserDefaults.standard.set(Double(split), forKey: "paneSplit") }
    }
    var palette = false
    /// The page of the settings shown, if they are.
    var settings: SettingsPage?

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: ["sidebarWidth": Double(Island.Window.sidebar), "paneSplit": 0.5])
        sidebar = !defaults.bool(forKey: "sidebarHidden")
        sidebarWidth = min(max(defaults.double(forKey: "sidebarWidth"), Island.Window.sidebarMin), Island.Window.sidebarMax)
        split = min(max(defaults.double(forKey: "paneSplit"), 0.1), 0.9)
    }

    func toggleSidebar() {
        withAnimation(Motion.move) { sidebar.toggle() }
    }
}

extension EnvironmentValues {
    /// Whether the window is wide enough for the sidebar.
    @Entry var sidebarFits = true
}

/// Where everything in the main window is, worked out from its size.
struct WindowPlan: Equatable {
    static let paneMin: CGFloat = 220

    let size: CGSize
    let sidebarShown: Bool
    let sidebarWidth: CGFloat
    let host: CGRect
    let left, right: CGFloat
    let jobsShown: Bool
    /// In a narrow window the jobs lie over the right pane.
    let jobsOver: Bool

    @MainActor
    init(_ size: CGSize, model: WindowModel, jobs: Bool) {
        let gap = Island.Window.gap
        self.size = size
        sidebarWidth = model.sidebarWidth
        sidebarShown = model.sidebar && size.width > Island.Window.sidebarNeeds
        let x = sidebarShown ? sidebarWidth + 2 * gap : gap
        host = CGRect(x: x, y: gap, width: max(size.width - x - gap, 0), height: max(size.height - 2 * gap, 0))
        jobsShown = jobs
        jobsOver = host.width < 2 * WindowPlan.paneMin + Island.Window.inspector || size.width <= Island.Window.inspectorNeeds
        let panes = max(host.width - (jobs && !jobsOver ? Island.Window.inspector : 0) - Island.Stroke.line, 0)
        let least = min(WindowPlan.paneMin, panes / 2)
        left = min(max((panes * model.split).rounded(), least), panes - least)
        right = panes - left
    }
}
