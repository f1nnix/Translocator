import Islands
import SwiftUI

/// The properties dialog (`DialogKindSnapshot.properties`), after the GPUI
/// shell's `crates/translocator/src/properties.rs`.
///
/// The details, the permission grid (owner / group / others × read /
/// write / execute, then setuid, setgid, sticky) as checkboxes sending
/// `PropertiesInput.bit`, the mode in octal and symbolic form, owner and
/// group (when the file system can chown), "Apply to enclosed items" (when
/// a folder is selected), and Apply (or Return), `PropertiesInput.apply`.
struct PropertiesDialog: View {
    let id: UInt64
    let dialog: PropertiesSnapshot
    @Environment(AppStore.self) private var store

    @Environment(\.island) private var theme

    var body: some View {
        FormCard(title: dialog.title, width: 480, cancel: cancel) {
            details
            permissions
            if dialog.canChown { ownership }
            if dialog.anyDir {
                Toggle(dialog.recursiveLabel, isOn: Binding(
                    get: { dialog.recursive },
                    set: { send(.recursive(on: $0)) }
                ))
                .toggleStyle(.checkbox)
            }
            if let note = dialog.elevatedNote {
                Text(note).islandText(.small).foregroundStyle(theme.color(\.error))
            }
        } foot: {
            Spacer(minLength: 0)
            Button("Cancel", action: cancel).buttonStyle(.words)
            Button("Apply") { send(.apply) }.buttonStyle(.filled)
        }
        .islandText(.row)
        .foregroundStyle(theme.color(\.text))
        .onCardKey { key in
            switch key {
            case .enter: send(.apply)
            case .escape: cancel()
            default: return key == .beside
            }
            return true
        }
    }

    private func cancel() { store.dialog(id, .cancel) }

    /// As in an inspector: what it is, small and quiet, before its value.
    private var details: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
            ForEach(dialog.details, id: \.self) { detail in
                GridRow {
                    Text(detail.label)
                        .islandText(.small)
                        .foregroundStyle(theme.color(\.dim))
                        .frame(width: 76, alignment: .leading)
                    Text(detail.value)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Color.clear.frame(width: 76, height: 1)
                    ForEach(dialog.columns, id: \.self) { column in
                        Text(column).islandText(.caption).foregroundStyle(theme.color(\.dim)).frame(width: 56, alignment: .leading)
                    }
                }
                .accessibilityHidden(true)
                ForEach(dialog.rows, id: \.label) { row in
                    GridRow {
                        Text(row.label).islandText(.small).foregroundStyle(theme.color(\.dim)).frame(width: 76, alignment: .leading)
                        ForEach(row.bits, id: \.bit) { bit in
                            checkbox(bit)
                                .labelsHidden()
                                .accessibilityLabel("\(row.label) \(bit.label.lowercased())")
                                .frame(width: 56, alignment: .leading)
                        }
                    }
                }
            }
            HStack(spacing: 16) {
                ForEach(dialog.specials, id: \.bit) { bit in checkbox(bit) }
                Spacer(minLength: 0)
                Text(dialog.modeText)
                    .font(.system(size: Island.Text.small.size, design: .monospaced))
                    .foregroundStyle(theme.color(\.dim))
                    .textSelection(.enabled)
                    .fixedSize()
                    .accessibilityLabel("Mode \(dialog.modeText)")
            }
        }
        .padding(14)
        .background(theme.color(\.fill), in: .rect(cornerRadius: Island.Radius.host, style: .continuous))
        .disabled(!dialog.canChmod)
    }

    private func checkbox(_ bit: PermissionBit) -> some View {
        Toggle(bit.label, isOn: Binding(
            get: { bit.on },
            set: { send(.bit(bit: bit.bit, on: $0)) }
        ))
        .toggleStyle(.checkbox)
    }

    private var ownership: some View {
        HStack(spacing: 12) {
            Text("Owner").islandText(.small).foregroundStyle(theme.color(\.dim)).frame(width: 76, alignment: .leading)
            CoreTextField(placeholder: "", core: dialog.owner) { send(.owner(name: $0)) }
                .islandField()
                .accessibilityLabel("Owner")
            Text("Group").islandText(.small).foregroundStyle(theme.color(\.dim))
            CoreTextField(placeholder: "", core: dialog.group) { send(.group(name: $0)) }
                .islandField()
                .accessibilityLabel("Group")
        }
    }

    private func send(_ input: PropertiesInput) {
        store.send(.properties(dialog: id, input: input))
    }
}
