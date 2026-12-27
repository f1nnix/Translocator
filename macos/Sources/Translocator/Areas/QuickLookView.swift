import AppKit
import ImageIO
import Islands
import PDFKit
import SwiftUI

/// Quick look (⌘Y), drawn in place of the pane opposite the active one
/// while `Snapshot.quick_look` is set: the GPUI shell's
/// `crates/translocator/src/quick_look.rs`.
///
/// A bar with the entry's name, the body (a centred message,
/// an image scaled to fit, a PDF's pages in a column, or read-only
/// coloured text with line numbers)
/// and the footer (kind, date, owner, mode; how much is shown). The core
/// follows the cursor and waits for it to settle before reading; the body
/// is fetched from `Core` only when `revision` moves, and images are
/// decoded off the main thread, so walking the list stays quick.
struct QuickLookView: View {
    let preview: QuickLookSnapshot
    /// Kept free at the left of the bar.
    let room: CGFloat
    @Environment(AppStore.self) private var store
    @Environment(\.island) private var theme
    /// The decoded image of a revision (nil inside: it could not be read).
    @State private var image: (revision: UInt64, image: NSImage?)?
    /// The parsed PDF of a revision (nil inside: it could not be read).
    @State private var pdf: (revision: UInt64, document: PDFDocument?)?

    var body: some View {
        VStack(spacing: 0) {
            Bar(room: room) {
                SidebarButton(side: preview.side)
                Text(preview.name.isEmpty ? "Quick Look" : preview.name)
                    .islandText(.rowStrong)
                    .foregroundStyle(theme.color(\.text))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, preview.side == .left ? 4 : Island.Row.text - Island.Button.edge)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                    .accessibilityAddTraits(.isHeader)
                IconButton("Close Quick Look", "xmark", key: store.keys.label("quick-look")) { store.command(.toggleQuickLook) }
                JobsButton(side: preview.side)
            }
            content(SyntaxPalette(Theme.shared.colors))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .task(id: imageKey) { await decode() }
        .task(id: pdfKey) { await loadPdf() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Quick Look")
    }

    @ViewBuilder
    private func content(_ palette: SyntaxPalette) -> some View {
        switch preview.body {
        case .nothing: message("Nothing to preview")
        case .reading: message("Reading…")
        case .note(let note): message(note)
        case .error(let error): message(error, error: true)
        case .text(let language):
            CodeView(
                revision: preview.revision,
                text: { store.core.quickLookText() },
                language: language,
                editable: false,
                palette: palette
            )
        case .pdf:
            if let pdf, pdf.revision == preview.revision {
                if let document = pdf.document {
                    PdfPreview(document: document, background: Theme.shared.colors.host, name: preview.name)
                } else {
                    message("This PDF cannot be shown")
                }
            } else {
                Color.clear
            }
        case .image:
            if let image, image.revision == preview.revision {
                if let picture = image.image {
                    Image(nsImage: picture)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        // Scaled down to fit, never up.
                        .frame(maxWidth: picture.size.width, maxHeight: picture.size.height)
                        .clipShape(.rect(cornerRadius: Island.Radius.mark, style: .continuous))
                        .padding(Island.Row.text)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel("Image \(preview.name)")
                } else {
                    message("This image cannot be shown")
                }
            } else {
                Color.clear
            }
        }
    }

    private func message(_ text: String, error: Bool = false) -> some View {
        EmptyNote(text, isError: error)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(preview.footer).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            if let shown = preview.shown { Text(shown).fixedSize() }
        }
        .font(Island.Text.caption.font.monospacedDigit())
        .foregroundStyle(theme.color(\.dim))
        .padding(.horizontal, Island.Row.text)
        .frame(height: Island.Base.head)
    }

    // ----- images ------------------------------------------------------------

    /// The revision to decode, when the body is an image.
    private var imageKey: UInt64? {
        if case .image = preview.body { preview.revision } else { nil }
    }

    private func decode() async {
        guard let revision = imageKey, image?.revision != revision else { return }
        let data = store.core.quickLookImage()
        let decoded = await Task.detached(priority: .userInitiated) { Decoded(data) }.value
        if Task.isCancelled { return }
        image = (revision, decoded.image)
    }
}

extension QuickLookView {
    /// The revision to load, when the body is a PDF.
    private var pdfKey: UInt64? {
        if case .pdf = preview.body { preview.revision } else { nil }
    }

    private func loadPdf() async {
        guard let revision = pdfKey, pdf?.revision != revision else { return }
        let data = store.core.quickLookPdf()
        let loaded = await Task.detached(priority: .userInitiated) { LoadedPdf(data) }.value
        if Task.isCancelled { return }
        pdf = (revision, loaded.document)
    }
}

/// An image decoded off the main thread: ImageIO's thumbnail (at most
/// 2048 pixels on a side, the right way up), or `NSImage` for what ImageIO
/// does not read (SVG).
private struct Decoded: @unchecked Sendable {
    let image: NSImage?

    init(_ data: Data) {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           CGImageSourceGetCount(source) > 0,
           let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        } else {
            image = NSImage(data: data)
        }
    }
}

/// A PDF in PDFKit's view: every page in one scrolling column, fitted to
/// the width, from the top.
private struct PdfPreview: NSViewRepresentable {
    let document: PDFDocument
    let background: NSColor
    let name: String

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.displaysPageBreaks = true
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        view.backgroundColor = background
        view.setAccessibilityLabel("PDF \(name)")
        guard view.document !== document else { return }
        view.document = document
        view.autoScales = true
        if let first = document.page(at: 0) { view.go(to: first) }
    }
}

/// A PDF parsed off the main thread; `nil` when PDFKit cannot read it or
/// it has no pages.
private struct LoadedPdf: @unchecked Sendable {
    let document: PDFDocument?

    init(_ data: Data) {
        let document = PDFDocument(data: data)
        self.document = (document?.pageCount ?? 0) > 0 ? document : nil
    }
}
