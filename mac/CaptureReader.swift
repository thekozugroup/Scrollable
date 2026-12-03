import AppKit
import AVKit
import PDFKit
import SwiftUI

struct CaptureReader: View {
    @EnvironmentObject private var model: LibraryModel
    let item: Capture

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.title.isEmpty ? "Untitled Capture" : item.title)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)

            if let source = item.url, let url = URL(string: source), ContentExtraction.isWebURL(url) {
                Link("Open Original", destination: url)
                    .help(url.absoluteString)
            }

            content.id(item.id)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.openURL, OpenURLAction { url in
            ContentExtraction.isWebURL(url) ? .systemAction : .discarded
        })
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case "pdf":
            if let file, let document = PDFDocument(url: file) {
                AnnotatedReader(itemID: item.id, vault: model.vault) { annotations, jump, selectionChanged in
                    CapturePDFView(document: document, annotations: annotations, jump: jump,
                                   selectionChanged: selectionChanged)
                }
                .id(model.vault)
            } else {
                savedText(emptyMessage: "PDF unavailable.")
            }
        case "image":
            if let file, let image = NSImage(contentsOf: file), image.size.width > 0, image.size.height > 0 {
                VStack(spacing: 8) {
                    CaptureImageView(image: image, title: item.title)
                    ReaderImageInsights(itemID: item.id, file: file, vault: model.vault)
                        .id(model.vault)
                }
            } else {
                savedText(emptyMessage: "Image unavailable.")
            }
        case "audio", "video":
            if let file, FileManager.default.isReadableFile(atPath: file.path) {
                CaptureMediaView(file: file, audioOnly: kind == "audio")
            } else {
                savedText(emptyMessage: "Media unavailable.")
            }
        case "link", "url", "web", "article":
            if item.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                savedText(emptyMessage: "No offline article text was saved.")
            } else {
                AnnotatedReader(itemID: item.id, vault: model.vault) { annotations, jump, selectionChanged in
                    CaptureArticleView(text: item.body, annotations: annotations, jump: jump,
                                       selectionChanged: selectionChanged)
                }
                .id(model.vault)
            }
        case "note", "markdown", "md":
            savedText(for: kind == "note" ? nil : file, markdown: true)
        case "text", "code":
            savedText(for: file, monospaced: kind == "code")
        default:
            savedText(emptyMessage: "No preview available.")
        }
    }

    private var kind: String {
        let kind = item.kind.lowercased()
        if kind == "file", let file { return ContentExtraction.attachmentKind(for: file) }
        return kind
    }

    private var file: URL? {
        guard let path = item.file, !path.isEmpty else { return nil }
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        if let url = URL(string: path), url.isFileURL, url.host == nil || url.host == "localhost" { return url }
        return nil
    }

    private func savedText(
        for attachment: URL? = nil, markdown: Bool = false, monospaced: Bool = false,
        emptyMessage: String = "No text was saved."
    ) -> some View {
        let text = item.body.isEmpty ? attachment.flatMap { try? ContentExtraction.readText($0) } ?? "" : item.body
        return ScrollView {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(emptyMessage).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if markdown {
                CaptureMarkdownView(text: text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(verbatim: text)
                    .font(monospaced ? .system(.body, design: .monospaced) : .body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .textSelection(.enabled)
    }
}

private struct CaptureMarkdownView: View {
    let text: String

    var body: some View {
        // shortcut: Render headings and inline Markdown, revisit for full block Markdown.
        let blocks = text.components(separatedBy: "\n\n")
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks.indices, id: \.self) { index in
                let block = blocks[index]
                let heading = block.prefix(while: { $0 == "#" }).count
                if (1...6).contains(heading), block.dropFirst(heading).first == " ",
                   !block.contains(where: \.isNewline) {
                    inline(String(block.dropFirst(heading + 1)))
                        .font(heading == 1 ? .title2 : .headline)
                        .accessibilityAddTraits(.isHeader)
                } else {
                    inline(block)
                }
            }
        }
    }

    private func inline(_ source: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let value = try? AttributedString(markdown: source, options: options) {
            return Text(value)
        }
        return Text(verbatim: source)
    }
}

private struct CaptureImageView: View {
    let image: NSImage
    let title: String
    @State private var zoom = 1.0

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Slider(value: $zoom, in: 1...4) { Text("Image zoom") }
                Button("Fit") { zoom = 1 }
                    .disabled(zoom == 1)
            }
            GeometryReader { geometry in
                let fit = min(geometry.size.width / image.size.width, geometry.size.height / image.size.height)
                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: image.size.width * fit * zoom, height: image.size.height * fit * zoom)
                        .accessibilityLabel(title.isEmpty ? "Captured image" : title)
                        .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                }
            }
        }
    }
}

private struct CaptureMediaView: NSViewRepresentable {
    let file: URL
    let audioOnly: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = audioOnly ? .inline : .floating
        view.player = AVPlayer(url: file)
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != file {
            view.player?.pause()
            view.player = AVPlayer(url: file)
        }
        view.controlsStyle = audioOnly ? .inline : .floating
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}

struct CaptureReader_Previews: PreviewProvider {
    @ViewBuilder static var previews: some View {
        let fixture = #"""
        {
          "id": "reader-preview", "title": "Field notes", "kind": "markdown",
          "body": "## Trail observations\n\nThe **north loop** is open. Bring water and a paper map.",
          "spaces": [], "triage": "inbox", "tags": [], "preference": "neutral",
          "favorite": false, "inbox": true, "trashed": false, "created_at": 0
        }
        """#
        if let item = try? JSONDecoder().decode(Capture.self, from: Data(fixture.utf8)) {
            CaptureReader(item: item).environmentObject(LibraryModel()).frame(width: 520, height: 340)
        } else {
            Text("Reader preview data could not be decoded.")
        }
    }
}
