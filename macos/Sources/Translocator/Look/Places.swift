import Foundation
import Islands

/// Where a pane is among the places of the sidebar, and the facet that
/// everything in it takes from there: the places take the six in order.
@MainActor
struct Places {
    let folders: [LocalFolderItem]
    let bookmarks: [BookmarkItem]
    private let byPath: [Data: Int]

    init(_ snapshot: Snapshot) {
        folders = snapshot.localFolders
        bookmarks = snapshot.bookmarks
        byPath = Dictionary(folders.enumerated().map { ($0.element.path, $0.offset) }, uniquingKeysWith: { a, _ in a })
    }

    /// Of the folders, then of the bookmarks.
    enum Place: Hashable {
        case folder(Int), bookmark(String)
    }

    func facet(_ place: Place) -> Island.Facet {
        switch place {
        case .folder(let ix): Island.Facet.of(ix)
        case .bookmark(let id): Island.Facet.of(folders.count + (bookmarks.firstIndex { $0.id == id } ?? 0))
        }
    }

    /// The nearest place the pane is in: of the folders above it the
    /// deepest one, or the bookmark of its server.
    func place(of pane: PaneSnapshot) -> Place? {
        switch pane.kind {
        case .local: nearest(pane.path).map(Place.folder)
        case .remote: server(pane.locationLabel)
        case .archive: pane.hostLocal ? nil : server(pane.locationLabel)
        }
    }

    private func nearest(_ path: Data) -> Int? {
        let slash = UInt8(ascii: "/")
        return folders.indices.filter { ix in
            let folder = folders[ix].path
            guard path.starts(with: folder) else { return false }
            return path.count == folder.count || folder.last == slash || path[path.startIndex + folder.count] == slash
        }.max { folders[$0].path.count < folders[$1].path.count }
    }

    private func server(_ label: String) -> Place? {
        bookmarks.first { $0.name == label && !$0.local }.map { .bookmark($0.id) }
            ?? bookmarks.first { $0.connected && !$0.local && ($0.summary?.contains(label) ?? false) }.map { .bookmark($0.id) }
    }

    /// The facets of a pane's folders.
    func facets(of pane: PaneSnapshot) -> FolderFacets {
        FolderFacets(own: place(of: pane).map(facet) ?? .indigo,
                     named: pane.kind == .local ? named(in: pane.path) : [:])
    }

    /// The places that are right in `folder`, by name.
    private func named(in folder: Data) -> [String: Island.Facet] {
        var out: [String: Island.Facet] = [:]
        let slash = UInt8(ascii: "/")
        for (path, ix) in byPath {
            guard let cut = path.lastIndex(of: slash), path.count > 1 else { continue }
            let parent = cut == path.startIndex ? Data([slash]) : path[path.startIndex..<cut]
            if parent.elementsEqual(folder) {
                out[String(decoding: path[path.index(after: cut)...], as: UTF8.self)] = facet(.folder(ix))
            }
        }
        return out
    }
}

/// What the folders of one list are coloured in.
struct FolderFacets: Equatable {
    var own: Island.Facet = .indigo
    var named: [String: Island.Facet] = [:]

    func of(_ name: String) -> Island.Facet { named[name] ?? own }
}
