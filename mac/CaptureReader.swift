import AppKit
import AVKit
import Carbon.HIToolbox
import PDFKit
import SwiftUI
import WebKit

struct CaptureReader: View {
    @EnvironmentObject private var model: LibraryModel
    let item: Capture
    var onNavigate: ((String) -> Void)? = nil

    var recordsOpen = true
    var navigationItems: [Capture]? = nil
    var peeking = false
    var mainPane = false
    var nextPage: (() -> Void)? = nil

    @State private var selectedID: Capture.ID?

    var body: some View {
        let items = navigationItems ?? model.items
        let current = selectedID.flatMap { id in items.first { $0.id == id } } ?? item
        let neighbors = ReaderNeighbors(id: current.id, in: items)
        let actions = ReaderGoActions(next: neighbors.next.map { id in { navigate(id) } } ?? nextPage,
                                      previous: neighbors.previous.map { id in { navigate(id) } })
        CaptureReaderContent(item: current, actions: actions, peeking: peeking)
            .id(ReaderIdentity(item: current.id, vault: model.vault))
            .task(id: ReaderIdentity(item: current.id, vault: model.vault)) {
                guard recordsOpen, !Task.isCancelled else { return }
                await model.recordOpen(current.id, refreshOrder: !mainPane)
            }
            .focusedSceneValue(\.readerGo, mainPane ? actions : nil)
            .background {
                if mainPane { ReaderArrowKeys(actions: actions) }
            }
            .onChange(of: item.id) { _, _ in selectedID = nil }
            .onChange(of: model.vault) { _, _ in selectedID = nil }
    }

    private func navigate(_ id: Capture.ID) {
        if let onNavigate { onNavigate(id) } else { selectedID = id }
    }

    private struct ReaderIdentity: Hashable {
        let item: Capture.ID
        let vault: URL
    }
}

private struct ReaderArrowKeys: NSViewRepresentable {
    let actions: ReaderGoActions

    func makeNSView(context: Context) -> KeyScope { KeyScope() }
    func updateNSView(_ view: KeyScope, context: Context) { view.actions = actions }

    static func dismantleNSView(_ view: KeyScope, coordinator: ()) { view.stopMonitoring() }

    final class KeyScope: NSView {
        var actions: ReaderGoActions?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      window.attachedSheet == nil,
                      event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return event }
                let action: (() -> Void)?
                switch event.keyCode {
                case UInt16(kVK_LeftArrow): action = actions?.previous
                case UInt16(kVK_RightArrow): action = actions?.next
                default: return event
                }
                guard let action, !Self.usesArrows(window.firstResponder) else { return event }
                action()
                return nil
            }
        }

        private static func usesArrows(_ responder: NSResponder?) -> Bool {
            var view = responder as? NSView
            while let current = view {
                if current is NSText || current is NSTextField || current is WKWebView || current is PDFView
                    || current is AVPlayerView || current is NSSlider { return true }
                view = current.superview
            }
            return false
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}

struct ReaderNeighbors {
    let previous: Capture.ID?
    let next: Capture.ID?

    init(id: Capture.ID, in items: [Capture]) {
        let index = items.firstIndex { $0.id == id }
        previous = index.flatMap { $0 > 0 ? items[$0 - 1].id : nil }
        next = index.flatMap { $0 + 1 < items.count ? items[$0 + 1].id : nil }
    }
}

private struct CaptureReaderContent: View {
    @EnvironmentObject private var model: LibraryModel
    let item: Capture
    let actions: ReaderGoActions
    let peeking: Bool
    @State private var copied = false
    @State private var copiedColor = false
    @State private var showingVoiceNotes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(item.title.isEmpty ? "Untitled Capture" : item.title)
                    .font(.title2.weight(.semibold))
                    .textSelection(.enabled)
                Spacer()
                if actions.previous != nil || actions.next != nil {
                    Button("Previous Capture", systemImage: "chevron.left") { actions.previous?() }
                        .disabled(actions.previous == nil)
                    Button("Next Capture", systemImage: "chevron.right") { actions.next?() }
                        .disabled(actions.next == nil)
                }
            }
            .labelStyle(.iconOnly)

            if let source {
                HStack {
                    Text(source.absoluteString)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy URL", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(source.absoluteString, forType: .string)
                    }
                    Link("Open in Browser", destination: source)

                }
                .font(.callout)
            }

            if isArticle, let source {
                LinkArticleReader(item: item, source: source, vault: model.vault)
                    .id(source)
            } else {
                content
            }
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
        case "post":
            PostReader(capture: item, vault: model.vault) { attachment in
                postMedia(attachment)
            }
        case "pdf":
            if let file, let document = PDFDocument(url: file) {
                AnnotatedReader(itemID: item.id, vault: model.vault) { annotations, jump, selectionChanged in
                    PDFReader(document: document, annotations: annotations, jump: jump,
                              selectionChanged: selectionChanged, vault: model.vault)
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
        case "audio", "voicenote", "video":
            let audioOnly = kind != "video"
            if let file, FileManager.default.isReadableFile(atPath: file.path) {
                if peeking && audioOnly {
                    PeekAudioWaveform(file: file)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ReaderMedia(file: file, audioOnly: audioOnly, vault: model.vault,
                                    captureID: item.id, loopMuted: peeking)
                        if kind == "voicenote" {
                            Picker("Voice Note", selection: $showingVoiceNotes) {
                                Text("Transcript").tag(false)
                                Text("Notes").tag(true)
                            }
                            .pickerStyle(.segmented)
                            if showingVoiceNotes {
                                CaptureNoteEditor(item: item, model: model)
                            } else {
                                ScrollView {
                                    Text(item.body.isEmpty ? "No transcript was saved." : item.body)
                                        .foregroundStyle(item.body.isEmpty ? .secondary : .primary)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                AudioTranscript(item: item, model: model)
                            }
                        } else if audioOnly {
                            AudioTranscript(item: item, model: model)
                        }
                    }
                }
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
            let text = item.body.isEmpty && kind != "note"
                ? file.flatMap { try? ContentExtraction.readText($0) } ?? ""
                : item.body
            AnnotatedReader(itemID: item.id, vault: model.vault) { annotations, jump, selectionChanged in
                ReaderNoteSurface(text: text, label: kind == "note" ? "Saved note" : "Saved Markdown",
                                  annotations: annotations, jump: jump, selectionChanged: selectionChanged,
                                  managedImage: InlineNoteImage.path(in: item), imageVault: model.vault,
                                  importedFromResurf: kind == "note" && item.id.hasPrefix("cap_"))
                    .overlay(alignment: .topLeading) {
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("No text was saved.").foregroundStyle(.secondary)
                        }
                    }
            }
            .id(model.vault)
        case "text", "code":
            savedText(for: file, monospaced: kind == "code")
        case "color":
            if let swatch = item.swatch {
                VStack(alignment: .leading, spacing: 10) {
                    RoundedRectangle(cornerRadius: 12).fill(swatch.color)
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
                        .frame(maxWidth: .infinity, minHeight: 80, maxHeight: 420)
                        .accessibilityLabel("Color swatch \(swatch.hex)")
                    HStack {
                        Text(verbatim: swatch.hex).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        Spacer()
                        Button(copiedColor ? "Copied" : "Copy Hex", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            copiedColor = NSPasteboard.general.setString(swatch.hex, forType: .string)
                        }
                        .accessibilityLabel("Copy color hex")
                        .accessibilityValue(copiedColor ? "Copied" : "")
                    }
                }
            } else {
                savedText(emptyMessage: "Color unavailable.")
            }
        default:
            savedText(emptyMessage: "No preview available.")
        }
    }

    @ViewBuilder
    private func postMedia(_ attachment: PostAttachment) -> some View {
        if let file = attachment.fileURL, FileManager.default.isReadableFile(atPath: file.path) {
            switch attachment.kind {
            case "pdf":
                if let document = PDFDocument(url: file) {
                    CapturePDFView(document: document, annotations: [], jump: nil, selectionChanged: { _ in })
                } else {
                    Text("PDF unavailable.")
                }
            case "image":
                if let image = NSImage(contentsOf: file), image.size.width > 0, image.size.height > 0 {
                    CaptureImageView(image: image, title: file.lastPathComponent)
                } else {
                    Text("Image unavailable.")
                }
            case "audio", "video":
                ReaderMedia(file: file, audioOnly: attachment.kind == "audio", vault: model.vault, captureID: item.id)
            case "markdown", "text", "code":
                if let text = try? ContentExtraction.readText(file) {
                    ScrollView {
                        Text(verbatim: text)
                            .font(attachment.kind == "code" ? .system(.body, design: .monospaced) : .body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    Text("Text unavailable.")
                }
            default:
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            }
        } else {
            Text("Attachment unavailable.")
        }
    }

    private var source: URL? {
        guard let raw = item.url, let url = URL(string: raw), ContentExtraction.isWebURL(url) else { return nil }
        return url
    }

    private var isArticle: Bool { ["link", "url", "web", "article"].contains(kind) }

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
        for attachment: URL? = nil, monospaced: Bool = false,
        emptyMessage: String = "No text was saved."
    ) -> some View {
        let text = item.body.isEmpty ? attachment.flatMap { try? ContentExtraction.readText($0) } ?? "" : item.body
        return ScrollView {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(emptyMessage).foregroundStyle(.secondary)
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

struct CaptureMarkdownView: View {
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
            CaptureReader(item: item, recordsOpen: false).environmentObject(LibraryModel()).frame(width: 520, height: 340)
        } else {
            Text("Reader preview data could not be decoded.")
        }
    }
}
