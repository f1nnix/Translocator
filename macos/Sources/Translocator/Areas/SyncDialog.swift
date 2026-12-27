import Islands
import SwiftUI

/// The synchronize-directories dialog (`DialogKindSnapshot.sync`), after
/// the GPUI shell's `crates/translocator/src/sync.rs`.
///
/// The two folders, Subfolders / the direction / Show identical / Compare
/// Again, the comparison state (spinner, error, empty), the plan rows with
/// their action buttons (`SyncInput.cycle`), fetched by range from
/// `Core.syncRows` and dropped when `rowsVersion` moves, the totals, and
/// Synchronize (or Return). Cancel, or closing it any other way, stops a
/// comparison still running.
struct SyncDialog: View {
    let id: UInt64
    let dialog: SyncSnapshot
    @Environment(AppStore.self) private var store
    @State private var pages = PagedRows<SyncRow>()

    @Environment(\.island) private var theme

    var body: some View {
        FormCard(title: dialog.title, width: 960, height: 640, cancel: cancel) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                end("Left", dialog.leftDisplay)
                end("Right", dialog.rightDisplay)
            }
            options
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        } foot: {
            VStack(alignment: .leading, spacing: 1) {
                Text(dialog.summary).foregroundStyle(theme.color(\.text))
                Text(dialog.note)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button("Cancel", action: cancel).buttonStyle(.words)
            Button("Synchronize") { send(.synchronize) }.buttonStyle(.filled).disabled(!dialog.canSynchronize)
        }
        .islandText(.row)
        .foregroundStyle(theme.color(\.text))
        .onCardKey { key in
            switch key {
            case .enter: if dialog.canSynchronize { send(.synchronize) }
            case .escape: cancel()
            default: return key == .beside
            }
            return true
        }
    }

    private func cancel() { store.dialog(id, .cancel) }

    private func end(_ name: String, _ path: String) -> some View {
        GridRow {
            Text(name).islandText(.small).foregroundStyle(theme.color(\.dim))
            Text(path).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
        }
    }

    private var options: some View {
        HStack(spacing: 14) {
            Pills(items: dialog.directions.map { .init(value: $0.direction, title: $0.label) }, chosen: dialog.direction) {
                send(.direction(direction: $0))
            }
            .padding(.leading, -9)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Direction")
            Toggle("Subfolders", isOn: Binding(get: { dialog.recursive }, set: { send(.recursive(on: $0)) }))
                .toggleStyle(.checkbox)
                .fixedSize()
            Toggle("Show identical", isOn: Binding(get: { dialog.showSame }, set: { send(.showSame(on: $0)) }))
                .toggleStyle(.checkbox)
                .fixedSize()
            Spacer(minLength: 0)
            Button("Compare again") { send(.compareAgain) }
                .buttonStyle(.words)
                .focusable(false)
                .disabled(!dialog.canCompare)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch dialog.body {
        case .comparing(let text):
            VStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(text).foregroundStyle(theme.color(\.dim))
            }
            .accessibilityElement(children: .combine)
        case .error(let text): FormError(text: text)
        case .empty(let text): EmptyNote(text)
        case .list:
            let version = dialog.rowsVersion
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("Name")
                        .padding(.leading, SyncRowView.action + 8 + Island.Row.iconBox + 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("State").frame(width: SyncRowView.state, alignment: .leading)
                    Text("Left").frame(width: SyncRowView.side, alignment: .leading)
                    Text("Right").frame(width: SyncRowView.side, alignment: .leading)
                }
                .islandText(.caption)
                .foregroundStyle(theme.color(\.dim))
                .padding(.horizontal, Island.Page.cellX)
                .frame(height: Island.Base.head)
                .accessibilityHidden(true)
                FormRows(count: Int(dialog.rowCount), label: "Items to synchronize") { ix in
                    SyncRowView(row: pages.row(ix, version: version) { start, count in
                        store.core.syncRows(dialog: id, start: start, count: count)
                    }) { send(.cycle(index: $0)) }
                }
            }
        }
    }

    private func send(_ input: SyncInput) {
        store.send(.sync(dialog: id, input: input))
    }
}

private struct SyncRowView: View {
    static let action = Island.Button.width
    static let state: CGFloat = 80
    static let side: CGFloat = 180

    let row: SyncRow?
    let cycle: (UInt32) -> Void
    @Environment(\.island) private var theme

    var body: some View {
        if let row {
            HStack(spacing: 8) {
                Button {
                    cycle(row.planIndex)
                } label: {
                    Image(systemName: row.icon.symbol)
                        .font(.system(size: Island.Icon.row))
                        .foregroundStyle(row.tint.color(theme))
                        .frame(width: Self.action, height: Island.Button.height)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help(row.tooltip)
                .accessibilityLabel(row.tooltip)
                Image(systemName: row.isDir ? "folder" : "doc")
                    .font(.system(size: Island.Icon.row))
                    .foregroundStyle(theme.color { row.isDir ? $0[.indigo] : $0.dim })
                    .frame(width: Island.Row.iconBox)
                    .accessibilityHidden(true)
                Text(row.rel)
                    .islandText(.rowStrong)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(row.isDir ? "\(row.rel), folder" : row.rel)
                Text(row.state).foregroundStyle(theme.color(\.dim)).frame(width: Self.state, alignment: .leading)
                side(row.left, newer: row.newer == .left, label: "Left")
                side(row.right, newer: row.newer == .right, label: "Right")
            }
            .islandText(.small)
            .lineLimit(1)
        } else {
            Color.clear
        }
    }

    /// The newer of the two is in the text's colour.
    private func side(_ text: String?, newer: Bool, label: String) -> some View {
        Text(text ?? "")
            .monospacedDigit()
            .foregroundStyle(theme.color(newer ? \.text : \.dim))
            .truncationMode(.tail)
            .frame(width: Self.side, alignment: .leading)
            .help(text ?? "")
            .accessibilityLabel(text.map { "\(label): \($0)\(newer ? ", newer" : "")" } ?? "\(label): none")
    }
}

extension SyncActionIcon {
    var symbol: String {
        switch self {
        case .arrowRight: "arrow.right"
        case .arrowLeft: "arrow.left"
        case .equal: "equal"
        case .triangleAlert: "exclamationmark.triangle"
        case .minus: "minus"
        }
    }
}

extension SyncTint {
    @MainActor
    func color(_ theme: Island.Theme) -> Color {
        switch self {
        case .accent: theme.color(\.accent)
        case .muted: theme.color(\.dim)
        case .warning: theme.color(\.error)
        }
    }
}
