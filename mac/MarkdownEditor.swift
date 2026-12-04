import AppKit
import SwiftUI

struct MarkdownEditor: View {
    @Binding var text: String
    var inlineImageAllowed = false
    var inlineImage: Data?
    var pendingImage: Data?
    var onImage: ((Data?) -> Void)?
    @State private var editor: InlineMarkdownTextView?
    @State private var slashQuery: NoteSlashQuery?
    @State private var slashSelection = 0
    @State private var preview = false
    @State private var imageNotice: String?

    private let formats = [
        ("Heading", "textformat.size", "## ", ""), ("Bold", "bold", "**", "**"),
        ("Italic", "italic", "_", "_"), ("Bulleted List", "list.bullet", "- ", ""),
        ("Quote", "text.quote", "> ", ""), ("Code Block", "chevron.left.forwardslash.chevron.right", "```\n", "\n```")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(formats, id: \.0) { item in
                    Button {
                        guard let editor, editor.string == text else { return }
                        editor.format(editor.selectedRange(), prefix: item.2, suffix: item.3)
                    } label: {
                        Image(systemName: item.1).frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain).help(item.0).accessibilityLabel(item.0)
                    .disabled(preview)
                }
                if inlineImageAllowed && InlineNoteImage.hasMarker(text) {
                    Menu("Image Width", systemImage: "arrow.left.and.right") {
                        ForEach(InlineNoteImage.Width.allCases, id: \.self) { width in
                            Button(width.rawValue.capitalized) { changeImageWidth(width) }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .help("Image Width")
                }
                Spacer()
                Toggle(isOn: $preview) { Label("Preview", systemImage: "eye").labelStyle(.iconOnly) }
                    .toggleStyle(.button).help("Preview Markdown")
            }
            .padding(6)
            Divider()
            if !preview, let query = slashQuery, !query.commands.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(query.commands.enumerated()), id: \.offset) { index, command in
                        Button {
                            apply(command, query: query)
                        } label: {
                            Label(command.title, systemImage: command.symbol)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(slashSelection == index ? Color.accentColor.opacity(0.2) : .clear,
                                            in: RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(slashSelection == index ? .isSelected : [])
                    }
                }
                .padding(6)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Note commands")
                Divider()
            }
            ZStack {
                MarkdownField(text: $text, editor: $editor, onImage: inlineImageAllowed ? onImage : nil,
                              pendingImage: pendingImage, imageRejected: { imageNotice = $0 },
                              slashChanged: inlineImageAllowed ? updateSlash : nil, slashKey: handleSlashKey)
                    .opacity(preview ? 0 : 1)
                    .allowsHitTesting(!preview)
                    .accessibilityHidden(preview)
                if preview {
                    if inlineImageAllowed && InlineNoteImage.hasMarker(text) {
                        ReaderNoteSurface(text: text, label: "Markdown preview", annotations: [], jump: nil,
                                          selectionChanged: { _ in }, inlineImage: inlineImage)
                    } else {
                        ScrollView {
                            CaptureMarkdownView(text: text).frame(maxWidth: .infinity, alignment: .leading).padding()
                        }
                    }
                }
            }
            if let imageNotice { Text(imageNotice).font(.caption).foregroundStyle(.secondary).padding(6) }
        }
        .frame(minHeight: 175)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
        .onChange(of: text) { _, _ in imageNotice = nil }
        .onChange(of: preview) { _, active in
            if active {
                slashQuery = nil
                if editor?.window?.firstResponder === editor { editor?.window?.makeFirstResponder(nil) }
            }
        }
    }

    private func updateSlash(_ query: NoteSlashQuery?) {
        guard !preview, slashQuery != query else { return }
        slashQuery = query
        slashSelection = 0
    }

    private func apply(_ command: NoteBlockCommand, query: NoteSlashQuery) {
        guard let editor, editor.string == text,
              NoteSlashQuery(source: editor.string, selection: editor.selectedRange()) == query else { return }
        slashQuery = nil
        editor.format(query.range, prefix: command.prefix, suffix: command.suffix, keepSelection: false)
    }

    private func handleSlashKey(_ action: Selector) -> Bool {
        guard !preview, let query = slashQuery, !query.commands.isEmpty else { return false }
        switch action {
        case #selector(NSResponder.moveDown(_:)):
            slashSelection = (slashSelection + 1) % query.commands.count
        case #selector(NSResponder.moveUp(_:)):
            slashSelection = (slashSelection + query.commands.count - 1) % query.commands.count
        case #selector(NSResponder.insertNewline(_:)):
            apply(query.commands[slashSelection], query: query)
        case #selector(NSResponder.cancelOperation(_:)):
            slashQuery = nil
        default:
            return false
        }
        return true
    }

    private func changeImageWidth(_ width: InlineNoteImage.Width) {
        let source = text as NSString
        var offset = 0
        while offset < source.length {
            let range = source.lineRange(for: NSRange(location: offset, length: 0))
            let line = source.substring(with: range).trimmingCharacters(in: .newlines)
            if InlineNoteImage.width(for: line) != nil {
                let marker = NSRange(location: range.location, length: line.utf16.count)
                if let editor, editor.string == text {
                    if editor.shouldChangeText(in: marker, replacementString: width.marker) {
                        editor.textStorage?.replaceCharacters(in: marker, with: width.marker)
                        editor.didChangeText()
                    }
                } else {
                    text = source.replacingCharacters(in: marker, with: width.marker)
                }
                return
            }
            offset = NSMaxRange(range)
        }
    }
}

private struct MarkdownField: NSViewRepresentable {
    @Binding var text: String
    @Binding var editor: InlineMarkdownTextView?
    let onImage: ((Data?) -> Void)?
    let pendingImage: Data?
    let imageRejected: (String) -> Void
    let slashChanged: ((NoteSlashQuery?) -> Void)?
    let slashKey: (Selector) -> Bool

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownField
        init(_ parent: MarkdownField) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            updateSlash(view)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if let view = notification.object as? NSTextView { updateSlash(view) }
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            parent.slashKey(commandSelector)
        }

        private func updateSlash(_ view: NSTextView) {
            let query = NoteSlashQuery(source: view.string, selection: view.selectedRange())
            parent.slashChanged?(query)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = InlineMarkdownTextView.scrollablePlainDocumentContentTextView()
        guard let view = scroll.documentView as? InlineMarkdownTextView else { return scroll }
        view.isRichText = false
        view.font = .systemFont(ofSize: 14)
        view.textContainerInset = NSSize(width: 9, height: 9)
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.allowsUndo = true
        view.setAccessibilityLabel("Body")
        view.string = text
        view.delegate = context.coordinator
        view.imagePaste = onImage
        view.pendingImage = pendingImage
        view.imageRejected = imageRejected
        if onImage != nil { view.registerForDraggedTypes([.png, .tiff, .fileURL]) }
        DispatchQueue.main.async { editor = view }
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let view = scroll.documentView as? InlineMarkdownTextView {
            view.imagePaste = onImage
            view.pendingImage = pendingImage
            view.imageRejected = imageRejected
            if view.string != text { view.string = text }
        }
    }
}

final class InlineMarkdownTextView: NSTextView {
    var imagePaste: ((Data?) -> Void)?
    var imageRejected: ((String) -> Void)?
    var pendingImage: Data?

    func format(_ range: NSRange, prefix: String, suffix: String, keepSelection: Bool = true) {
        let source = string as NSString
        guard range.location != NSNotFound, range.location <= source.length,
              range.length <= source.length - range.location else { return }
        let selection = keepSelection ? source.substring(with: range) : ""
        let replacement = prefix + selection + suffix
        guard shouldChangeText(in: range, replacementString: replacement) else { return }
        textStorage?.replaceCharacters(in: range, with: replacement)
        setSelectedRange(NSRange(location: range.location + prefix.utf16.count, length: selection.utf16.count))
        didChangeText()
        window?.makeFirstResponder(self)
    }

    override func paste(_ sender: Any?) {
        if !insertImage(from: .general, selection: selectedRange()) { super.paste(sender) }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let point = convert(sender.draggingLocation, from: nil)
        let offset = characterIndexForInsertion(at: point)
        if insertImage(from: sender.draggingPasteboard, selection: NSRange(location: offset, length: 0)) { return true }
        return super.performDragOperation(sender)
    }

    func insertImage(from board: NSPasteboard, selection: NSRange) -> Bool {
        guard imagePaste != nil else { return false }
        let direct = board.data(forType: .png) ?? board.data(forType: .tiff)
            ?? board.data(forType: NSPasteboard.PasteboardType("public.jpeg"))
        let file = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])?.first as? URL
        guard let data = direct ?? file.flatMap(InlineNoteImage.regularData) else { return false }
        guard let png = InlineNoteImage.png(data) else {
            if direct == nil { return false }
            imageRejected?("This image could not be read or exceeds the inline image limit.")
            return true
        }
        // shortcut: one managed image per note, expand when attachment slots support independent images.
        if InlineNoteImage.hasMarker(string) {
            imageRejected?("Remove the existing image before inserting another.")
            return true
        }
        let source = string as NSString
        guard selection.location != NSNotFound, selection.location <= source.length,
              selection.length <= source.length - selection.location else { return false }
        let prefix = selection.location > 0 ? "\n\n" : ""
        let suffix = NSMaxRange(selection) < source.length ? "\n\n" : "\n"
        let insertion = prefix + InlineNoteImage.Width.full.marker + suffix
        let undo = undoManager
        undo?.beginUndoGrouping()
        defer { undo?.endUndoGrouping() }
        guard shouldChangeText(in: selection, replacementString: insertion) else { return true }
        textStorage?.replaceCharacters(in: selection, with: insertion)
        didChangeText()
        setSelectedRange(NSRange(location: selection.location + insertion.utf16.count, length: 0))
        replacePendingImage(png)
        return true
    }

    private func replacePendingImage(_ image: Data?) {
        let previous = pendingImage
        undoManager?.registerUndo(withTarget: self) { $0.replacePendingImage(previous) }
        pendingImage = image
        imagePaste?(image)
    }
}
