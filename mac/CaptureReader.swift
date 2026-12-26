import AppKit
import Carbon.HIToolbox
import PDFKit
import SwiftUI

struct CaptureReader: View {
    @EnvironmentObject private var model: LibraryModel
    let item: Capture
    var onNavigate: ((String) -> Void)? = nil

    var recordsOpen = true
    var navigationItems: [Capture]? = nil
    var peeking = false
    struct MainPane {
        let back: () -> Void
        let clearance: CGFloat
        let loading: Bool
        var graphOrder: [String]? = nil
        var backTitle: String { graphOrder == nil ? "Back to Library" : "Back to Graph" }
    }
    var mainPane: MainPane? = nil
    var titleInToolbar = false
    var nextPage: (() -> Void)? = nil

    @State private var selectedID: Capture.ID?

    var body: some View {
        let items = navigationItems ?? model.items
        let current = selectedID.flatMap { id in items.first { $0.id == id } } ?? item
        let neighbors = mainPane?.graphOrder.map { ReaderNeighbors(id: current.id, order: $0) }
            ?? ReaderNeighbors(id: current.id, in: items)
        let actions = ReaderGoActions(next: neighbors.next.map { id in { navigate(id) } } ?? nextPage,
                                      previous: neighbors.previous.map { id in { navigate(id) } })
        CaptureReaderContent(item: current, actions: actions, peeking: peeking,
                             titleInToolbar: titleInToolbar, mainPane: mainPane)
            .id(ReaderIdentity(item: current.id, vault: model.vault))
            .task(id: ReaderIdentity(item: current.id, vault: model.vault)) {
                guard recordsOpen, !Task.isCancelled else { return }
                await model.recordOpen(current.id, refreshOrder: mainPane == nil)
            }
            .focusedSceneValue(\.readerGo, mainPane == nil ? nil : actions)
            .background {
                if mainPane != nil { ReaderArrowKeys(actions: actions) }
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
                if current is NSText || current is NSTextField || current is PDFView || current is NSSlider { return true }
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
        self.init(id: id, order: items.lazy.map(\.id))
    }

    init<C: RandomAccessCollection>(id: Capture.ID, order: C) where C.Element == Capture.ID, C.Index == Int {
        let index = order.firstIndex(of: id)
        previous = index.flatMap { $0 > order.startIndex ? order[$0 - 1] : nil }
        next = index.flatMap { $0 + 1 < order.endIndex ? order[$0 + 1] : nil }
    }
}

private struct CaptureReaderContent: View {
    @EnvironmentObject private var model: LibraryModel
    let item: Capture
    let actions: ReaderGoActions
    let peeking: Bool
    let titleInToolbar: Bool
    let mainPane: CaptureReader.MainPane?
    @State private var copied = false
    @State private var copiedColor = false
    @State private var showingVoiceNotes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !titleInToolbar || actions.previous != nil || actions.next != nil {
                HStack {
                    if let mainPane {
                        Button(mainPane.backTitle, systemImage: "chevron.left", action: mainPane.back)
                            .buttonStyle(FrostedIconButtonStyle())
                            .help(mainPane.backTitle)
                            .keyboardShortcut(.cancelAction)
                    }
                    if !titleInToolbar {
                        let title = item.title.isEmpty ? "Untitled Capture" : item.title
                        Text(title)
                            .font(mainPane == nil ? .title2.weight(.semibold) : .headline)
                            .lineLimit(mainPane == nil ? nil : 1)
                            .textSelection(.enabled)
                            .help(title)
                    }
                    Spacer()
                    if mainPane?.loading == true {
                        ProgressView().controlSize(.small).accessibilityLabel("Loading next capture")
                    }
                    if actions.previous != nil || actions.next != nil {
                        HStack(spacing: 0) {
                            Button { actions.previous?() } label: {
                                Label("Previous Capture", systemImage: "chevron.left")
                                    .frame(width: 30, height: 30).contentShape(Rectangle())
                            }
                            .disabled(actions.previous == nil).help("Previous Capture")
                            Button { actions.next?() } label: {
                                Label("Next Capture", systemImage: "chevron.right")
                                    .frame(width: 30, height: 30).contentShape(Rectangle())
                            }
                            .disabled(actions.next == nil).help("Next Capture")
                        }
                        .buttonStyle(LibraryPressStyle())
                        .modifier(LibraryToolbarCapsule(horizontalPadding: 3))
                    }
                }
                .labelStyle(.iconOnly)
                .padding(.leading, mainPane?.clearance ?? 0)
                .frame(height: mainPane == nil ? nil : LibraryTitleBar.height)
            }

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

            content
        }
        .padding([.horizontal, .bottom])
        .padding(.top, mainPane == nil ? 14 : 0)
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
                    CapturePDFView(document: document, annotations: annotations, jump: jump,
                                   selectionChanged: selectionChanged, vault: model.vault)
                }
                .id(model.vault)
            } else {
                savedText(emptyMessage: "PDF unavailable.")
            }
        case "image":
            if let file, let image = NSImage(contentsOf: file), image.size.width > 0, image.size.height > 0 {
                CaptureImageView(image: image, file: file, vault: model.vault, title: item.title, itemID: item.id)
            } else {
                savedText(emptyMessage: "Image unavailable.")
            }
        case "audio", "voicenote", "video":
            if let file, FileManager.default.isReadableFile(atPath: file.path) {
                VStack(alignment: .leading, spacing: 8) {
                    Button("Open Original", systemImage: "arrow.up.forward.app") {
                        NSWorkspace.shared.open(file)
                    }
                    if kind == "voicenote" {
                        Picker("Voice Note", selection: $showingVoiceNotes) {
                            Text("Transcript").tag(false)
                            Text("Notes").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if showingVoiceNotes {
                            CaptureNoteEditor(item: item, model: model)
                        } else {
                            AudioTranscript(item: item, model: model)
                        }
                    } else if kind == "audio" {
                        AudioTranscript(item: item, model: model)
                    }
                }
            } else {
                savedText(emptyMessage: "Media unavailable.")
            }
        case "link", "url", "web", "article":
            if source == nil {
                Text("Source URL unavailable.").foregroundStyle(.secondary)
            }
        case "note", "markdown", "md":
            let text = item.body.isEmpty && kind != "note"
                ? file.flatMap { try? ContentExtraction.readText($0) } ?? ""
                : item.body
            AnnotatedReader(itemID: item.id, vault: model.vault) { annotations, jump, selectionChanged in
                ReaderNoteSurface(text: text, label: kind == "note" ? "Saved note" : "Saved Markdown",
                                  annotations: annotations, jump: jump, selectionChanged: selectionChanged,
                                  managedImage: InlineNoteImage.path(in: item), imageVault: model.vault,
                                  importedFromArchive: kind == "note" && item.id.hasPrefix("cap_"))
                    .overlay(alignment: .topLeading) {
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("No text was saved.").foregroundStyle(.secondary)
                        }
                    }
            }
            .id(model.vault)
        case "text", "code":
            savedText(for: file, monospaced: kind == "code")
        case "quote" where titleInToolbar && !item.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text("“")
                        .font(.system(size: 44, design: .serif))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                    Text(verbatim: item.body)
                        .font(.system(size: 24, design: .serif))
                        .textSelection(.enabled)
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 104)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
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
                    CaptureImageView(image: image, file: file, vault: model.vault, title: file.lastPathComponent)
                } else {
                    Text("Image unavailable.")
                }
            case "audio", "video":
                Button("Open Original", systemImage: "arrow.up.forward.app") {
                    NSWorkspace.shared.open(file)
                }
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
    let file: URL
    let vault: URL
    let title: String
    var itemID: String? = nil
    @State private var zoom = 1.0

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                let fit = min(geometry.size.width / image.size.width, geometry.size.height / image.size.height)
                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: image.size.width * fit * zoom, height: image.size.height * fit * zoom)
                        .accessibilityLabel(title.isEmpty ? "Captured image" : title)
                        .onDrag {
                            guard let url = CaptureDrag.original(file, vault: vault) else { return NSItemProvider() }
                            return NSItemProvider(object: url as NSURL)
                        }
                        .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                }
            }
            if let itemID {
                ReaderImageInsights(itemID: itemID, file: file, vault: vault, zoom: $zoom)
                    .id(vault)
            } else {
                ReaderZoomControls(zoom: $zoom)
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
