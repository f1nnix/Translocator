import Islands
import SwiftUI

/// The first sidebar, right on the background: this Mac's folders, then the
/// bookmarks. A click opens one in the active pane.
struct Sidebar: View {
    @Environment(AppStore.self) private var store
    @Namespace private var shade

    var body: some View {
        let places = Places(store.snapshot)
        let active = store.snapshot.active
        let picked = places.place(of: store.pane(active))
        VStack(spacing: 0) {
            WindowGrip().frame(height: Island.Window.bar + Island.Window.gap)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(places.folders.enumerated()), id: \.offset) { ix, folder in
                        row(folder.label, folder.icon.symbol, .folder(ix), places, picked, help: folder.display) { side in
                            store.pane(side, .openLocal(path: folder.path))
                        }
                    }
                    if !places.bookmarks.isEmpty {
                        Color.clear.frame(height: 14)
                    }
                    ForEach(places.bookmarks, id: \.id) { bookmark in
                        row(bookmark.name, bookmark.symbol, .bookmark(bookmark.id), places, picked,
                            help: bookmark.summary ?? bookmark.name, connected: bookmark.connected) { side in
                            store.pane(side, .openBookmark(id: bookmark.id))
                        }
                    }
                }
                .animation(Motion.move, value: picked)
                .animation(Motion.move, value: places.bookmarks.map(\.id))
            }
            .scrollIndicators(.never)
            HStack(spacing: Island.Button.step - Island.Button.width) {
                IconButton("Settings", "gearshape", key: store.keys.label("open-settings")) { store.command(.openSettings) }
                IconButton("New bookmark", "plus", key: store.keys.label("new-bookmark")) { store.command(.newBookmark) }
                Spacer(minLength: 0)
            }
            .padding(.leading, Island.Row.inset)
            .padding(.top, 4)
            .frame(height: Island.Row.foot, alignment: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Places")
    }

    private func row(
        _ name: String, _ icon: String, _ place: Places.Place, _ places: Places, _ picked: Places.Place?, help: String,
        connected: Bool = false, open: @escaping (Side) -> Void
    ) -> some View {
        SidebarRow(name: name, icon: icon, facet: places.facet(place), picked: picked == place, connected: connected,
                   shade: shade) { open(store.snapshot.active) }
            .help(help)
            .contextMenu {
                Button("Open in the Left Pane") { open(.left) }
                Button("Open in the Right Pane") { open(.right) }
                if case .bookmark = place {
                    Divider()
                    Button("Bookmarks…") { store.command(.manageBookmarks) }
                }
            }
    }
}

private struct SidebarRow: View {
    let name, icon: String
    let facet: Island.Facet
    let picked, connected: Bool
    let shade: Namespace.ID
    let open: () -> Void
    @State private var over = false
    @Environment(\.island) private var theme

    var body: some View {
        Button(action: open) {
            HStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: Island.Icon.row))
                    .foregroundStyle(theme.color { $0[facet, picked: picked] })
                    .frame(width: Island.Row.iconBox)
                Text(name)
                    .islandText(.row)
                    .foregroundStyle(theme.color(\.text))
                    .lineLimit(1)
                    .padding(.leading, Island.Row.label - Island.Row.icon - Island.Row.iconBox)
                Spacer(minLength: 4)
                if connected {
                    Circle().fill(theme.color(\.accent)).frame(width: 5, height: 5).transition(.opacity)
                }
            }
            .padding(.leading, Island.Row.icon)
            .padding(.trailing, Island.Row.count)
            .frame(height: Island.Row.height)
            .background {
                let shape = RoundedRectangle(cornerRadius: Island.Radius.row, style: .continuous)
                if picked {
                    shape.fill(theme.color(\.row)).matchedGeometryEffect(id: "picked", in: shade)
                } else {
                    shape.fill(theme.color(\.rowHover)).opacity(over ? 1 : 0)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { over = $0 }
        .animation(Motion.shade, value: over)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityValue(connected ? "connected" : "")
    }
}
