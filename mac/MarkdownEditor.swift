import AppKit
import SwiftUI

struct MarkdownEditor: View {
    @Binding var text: String
    var inlineImageAllowed = false
    var inlineImage: Data?
    var pendingImage: Data?
    var onImage: ((Data?) -> Void)?
    var pageStyle = false
    @Binding var showingFormatting: Bool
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
            if !pageStyle || showingFormatting {
                HStack(spacing: 8) {
                    ForEach(formats, id: \.0) { item in
                        Button {
                            guard let editor, editor.string == text else { return }
                            if inlineImageAllowed && (item.2 == "**" || item.2 == "_") {
                                editor.toggleEmphasis(delimiter: item.2 == "_" ? "*" : item.2)
                            } else {
                                editor.format(editor.selectedRange(), prefix: item.2, suffix: item.3)
                            }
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
            }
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
                              slashChanged: inlineImageAllowed ? updateSlash : nil, slashKey: handleSlashKey,
                              pageStyle: pageStyle)
                    .opacity(preview ? 0 : 1)
                    .allowsHitTesting(!preview)
                    .accessibilityHidden(preview)
                if pageStyle && text.isEmpty && !preview {
                    Text("Start writing, or press ‘/’ for commands")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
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
        .overlay {
            if !pageStyle {
                RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary).allowsHitTesting(false)
            }
        }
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
    @Environment(\.isEnabled) private var isEnabled
    @Binding var text: String
    @Binding var editor: InlineMarkdownTextView?
    let onImage: ((Data?) -> Void)?
    let pendingImage: Data?
    let imageRejected: (String) -> Void
    let slashChanged: ((NoteSlashQuery?) -> Void)?
    let slashKey: (Selector) -> Bool
    let pageStyle: Bool

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownField
        var keyMonitor: Any?
        init(_ parent: MarkdownField) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            updateSlash(view)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if let view = notification.object as? NSTextView { updateSlash(view) }
            (notification.object as? InlineMarkdownTextView)?.updateMarkerVisibility()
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
        view.isEditable = isEnabled
        view.font = .systemFont(ofSize: 14)
        view.textColor = .textColor
        view.textContainerInset = pageStyle ? .zero : NSSize(width: 9, height: 9)
        if pageStyle {
            scroll.drawsBackground = false
            view.drawsBackground = false
            view.textContainer?.lineFragmentPadding = 0
        }
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.allowsUndo = true
        view.setAccessibilityLabel("Body")
        view.string = text
        if slashChanged != nil { view.enableMarkdownPresentation() }
        view.delegate = context.coordinator
        view.imagePaste = onImage
        view.pendingImage = pendingImage
        view.imageRejected = imageRejected
        if onImage != nil { view.registerForDraggedTypes([.png, .tiff, .fileURL]) }
        if slashChanged != nil {
            context.coordinator.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view] event in
                guard let view, view.isEditable, view.window?.firstResponder === view, !view.hasMarkedText(),
                      let key = event.charactersIgnoringModifiers?.lowercased() else { return event }
                let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                switch (modifiers, key) {
                case (.command, "b"): view.toggleEmphasis(delimiter: "**")
                case (.command, "i"): view.toggleEmphasis(delimiter: "*")
                case (.command, "e") where pageStyle: view.wrapSelection(with: "`")
                case ([.command, .option], "x") where pageStyle: view.wrapSelection(with: "~~")
                case ([.command, .option], "0") where pageStyle: view.replaceBlockPrefix(with: "")
                case ([.command, .option], "1") where pageStyle: view.replaceBlockPrefix(with: "# ")
                case ([.command, .option], "2") where pageStyle: view.replaceBlockPrefix(with: "## ")
                case ([.command, .option], "3") where pageStyle: view.replaceBlockPrefix(with: "### ")
                case ([.command, .shift], "b") where pageStyle: view.replaceBlockPrefix(with: "> ")
                case ([.command, .option], "7") where pageStyle: view.replaceBlockPrefix(with: "1. ")
                case ([.command, .option], "8") where pageStyle: view.replaceBlockPrefix(with: "- ")
                case ([.command, .option], "c") where pageStyle:
                    view.format(view.selectedRange(), prefix: "```\n", suffix: "\n```")
                case (.shift, "\r") where pageStyle: view.insertNewline(nil)
                default: return event
                }
                return nil
            }
        }
        DispatchQueue.main.async {
            editor = view
            if pageStyle { view.window?.makeFirstResponder(view) }
        }
        return scroll
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        if let monitor = coordinator.keyMonitor {
            NSEvent.removeMonitor(monitor)
            coordinator.keyMonitor = nil
        }
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let view = scroll.documentView as? InlineMarkdownTextView {
            let restoreFocus = pageStyle && isEnabled && !view.isEditable
            view.isEditable = isEnabled
            if restoreFocus { view.window?.makeFirstResponder(view) }
            view.imagePaste = onImage
            view.pendingImage = pendingImage
            view.imageRejected = imageRejected
            if !view.string.utf8.elementsEqual(text.utf8) {
                view.string = text
                view.updateMarkdownPresentation()
            }
        }
    }
}

struct NoteShortcutHelp: View {
    let close: () -> Void
    @FocusState private var closeFocused: Bool

    private let sections: [(String, [(String, String, String)])] = [
        ("Text style", [("Bold", "**text**", "⌘B"), ("Italic", "*text*", "⌘I"),
                        ("Strikethrough", "~~text~~", "⌘⌥X"), ("Inline code", "`code`", "⌘E"),
                        ("Highlight", "==text==", "")]),
        ("Headings", [("Paragraph", "", "⌘⌥0"), ("Heading 1", "#", "⌘⌥1"),
                      ("Heading 2", "##", "⌘⌥2"), ("Heading 3", "###", "⌘⌥3")]),
        ("Blocks", [("Quote", ">", "⌘⇧B"), ("Code block", "```", "⌘⌥C"), ("Divider", "---", "")]),
        ("Lists", [("Bullet list", "-", "⌘⌥8"), ("Numbered list", "1.", "⌘⌥7"),
                   ("Checklist", "- [ ]", "")]),
        ("Editing", [("Undo", "", "⌘Z"), ("Redo", "", "⌘⇧Z"), ("Line break", "", "⇧↩")])
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Markdown shortcuts").font(.system(size: 13, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill", action: close)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 17))
                    .foregroundStyle(.secondary)
                    .focusable()
                    .focused($closeFocused)
                    .focusEffectDisabled()
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 46)
            sectionDivider
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                        if index > 0 {
                            sectionDivider
                                .padding(.top, index == 2 ? 22 : 16)
                                .padding(.bottom, 22)
                        }
                        Text(section.0)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.bottom, 6)
                        ForEach(section.1, id: \.0) { row in
                            HStack(spacing: 10) {
                                Text(row.0).font(.system(size: 13)).foregroundStyle(.primary)
                                Spacer()
                                if !row.1.isEmpty { Text(row.1).font(.system(size: 12)) }
                                if !row.2.isEmpty {
                                    Text(row.2).font(.system(size: 12, weight: .medium))
                                        .padding(.horizontal, 5).padding(.vertical, 4)
                                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                                }
                            }
                            .foregroundStyle(.secondary)
                            .accessibilityElement(children: .combine)
                            .frame(height: 39)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
        }
        .frame(maxWidth: 420, maxHeight: 546)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.18), radius: 28, y: 10)
        .padding(16)
        .padding(.bottom, 32)
        .accessibilityElement(children: .contain)
        .onAppear { closeFocused = true }
        .onExitCommand(perform: close)
    }

    private var sectionDivider: some View {
        Rectangle().fill(.primary.opacity(0.025)).frame(height: 1)
            .accessibilityHidden(true)
    }
}

final class InlineMarkdownTextView: NSTextView, NSLayoutManagerDelegate {
    var imagePaste: ((Data?) -> Void)?
    var imageRejected: ((String) -> Void)?
    var pendingImage: Data?
    private var markdownPresentationEnabled = false
    private var markdownMarkers = IndexSet()
    private var hiddenMarkdownMarkers = IndexSet()
    private static let inlineOptions = AttributedString.MarkdownParsingOptions(
        interpretedSyntax: .inlineOnlyPreservingWhitespace, appliesSourcePositionAttributes: true)
    private static let highlightDelimiter = try! NSRegularExpression(pattern: "={2,}")

    func enableMarkdownPresentation() {
        markdownPresentationEnabled = true
        // Suppress marker glyphs while keeping the storage offsets used by edits and undo.
        layoutManager?.delegate = self
        updateMarkdownPresentation()
    }

    override func didChangeText() {
        updateMarkdownPresentation()
        super.didChangeText()
    }

    func toggleEmphasis(delimiter: String) {
        let selection = selectedRange()
        let source = string as NSString
        let width = delimiter.utf16.count
        if selection.location >= width, selection.location <= source.length,
           selection.length <= source.length - selection.location,
           width <= source.length - NSMaxRange(selection) {
            let start = selection.location - width
            let end = NSMaxRange(selection)
            let opening = NSRange(location: start, length: width)
            let closing = NSRange(location: end, length: width)
            let hasLeading = source.substring(with: opening) == delimiter
            let hasTrailing = source.substring(with: closing) == delimiter
            if hasLeading, hasTrailing, selection.length == 0 {
                format(NSUnionRange(opening, closing), prefix: "", suffix: "", keepSelection: false)
                return
            }
            if hasLeading, hasTrailing, markdownMarkers.contains(integersIn: start..<selection.location),
               markdownMarkers.contains(integersIn: end..<end + width) {
                let content = source.substring(with: selection)
                let span = NSUnionRange(opening, closing)
                guard shouldChangeText(in: span, replacementString: content) else { return }
                textStorage?.replaceCharacters(in: span, with: content)
                setSelectedRange(NSRange(location: start, length: selection.length))
                didChangeText()
                window?.makeFirstResponder(self)
                return
            }
        }
        if selection.length == 0, selection.location <= source.length,
           width <= source.length - selection.location {
            let end = selection.location + width
            let closing = NSRange(location: selection.location, length: width)
            if markdownMarkers.contains(integersIn: selection.location..<end),
               source.substring(with: closing) == delimiter {
                setSelectedRange(NSRange(location: end, length: 0))
                updateMarkerVisibility()
                window?.makeFirstResponder(self)
                return
            }
        }
        format(selection, prefix: delimiter, suffix: delimiter)
    }

    func wrapSelection(with delimiter: String) {
        let selection = selectedRange()
        let source = string as NSString
        let width = delimiter.utf16.count
        if selection.location >= width, NSMaxRange(selection) + width <= source.length {
            let opening = NSRange(location: selection.location - width, length: width)
            let closing = NSRange(location: NSMaxRange(selection), length: width)
            if source.substring(with: opening) == delimiter, source.substring(with: closing) == delimiter {
                let span = NSUnionRange(opening, closing)
                let content = source.substring(with: selection)
                guard shouldChangeText(in: span, replacementString: content) else { return }
                textStorage?.replaceCharacters(in: span, with: content)
                setSelectedRange(NSRange(location: opening.location, length: selection.length))
                didChangeText()
                return
            }
        }
        if selection.length == 0, NSMaxRange(selection) + width <= source.length,
           source.substring(with: NSRange(location: selection.location, length: width)) == delimiter {
            setSelectedRange(NSRange(location: selection.location + width, length: 0))
            return
        }
        format(selection, prefix: delimiter, suffix: delimiter)
    }

    func replaceBlockPrefix(with prefix: String) {
        let selection = selectedRange()
        let source = string as NSString
        guard NSMaxRange(selection) <= source.length else { return }
        let line = source.lineRange(for: NSRange(location: selection.location, length: 0))
        let marker = source.range(of: #"^(?:#{1,6}|>|[-+*](?: \[[ xX]\])?|[0-9]+[.)])[ \t]+"#,
                                  options: [.regularExpression, .anchored], range: line)
        let current = marker.location == NSNotFound ? NSRange(location: line.location, length: 0) : marker
        guard source.substring(with: current) != prefix,
              shouldChangeText(in: current, replacementString: prefix) else { return }
        let caret = max(NSMaxRange(current), selection.location)
        let end = max(caret, NSMaxRange(selection))
        textStorage?.replaceCharacters(in: current, with: prefix)
        setSelectedRange(NSRange(location: caret - current.length + prefix.utf16.count, length: end - caret))
        didChangeText()
    }

    override func becomeFirstResponder() -> Bool {
        let focused = super.becomeFirstResponder()
        if focused { updateMarkerVisibility(editing: true) }
        return focused
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { updateMarkerVisibility(editing: false) }
        return resigned
    }

    func updateMarkdownPresentation() {
        guard markdownPresentationEnabled, !hasMarkedText(), let storage = textStorage else { return }
        let source = string as NSString
        let fullRange = NSRange(location: 0, length: source.length)
        let bodyFont = NSFont.systemFont(ofSize: 14)
        markdownMarkers.removeAll()
        storage.beginEditing()
        for attribute in [NSAttributedString.Key.strikethroughStyle, .backgroundColor] {
            storage.removeAttribute(attribute, range: fullRange)
        }
        storage.addAttributes([.font: bodyFont, .foregroundColor: NSColor.textColor], range: fullRange)
        var fence: (marker: Character, width: Int)?
        source.enumerateSubstrings(in: fullRange, options: .byLines) { line, range, _, _ in
            guard let line else { return }
            let indent = line.prefix(while: { $0 == " " }).count
            guard indent <= 3, line.first != "\t" else { return }
            let trimmed = line.dropFirst(indent)
            if let marker = trimmed.first, marker == "`" || marker == "~" {
                let width = trimmed.prefix(while: { $0 == marker }).count
                if width >= 3 {
                    let trailer = trimmed.dropFirst(width)
                    if let open = fence {
                        if marker == open.marker, width >= open.width, trailer.allSatisfy(\.isWhitespace) {
                            fence = nil
                        }
                    } else if marker == "~" || !trailer.contains("`") {
                        fence = (marker, width)
                    }
                    return
                }
            }
            guard fence == nil else { return }
            let level = trimmed.prefix(while: { $0 == "#" }).count
            var font = bodyFont
            var inlineRange = range
            if (1...6).contains(level),
               let separator = trimmed.dropFirst(level).first, separator == " " || separator == "\t" {
                let markerStart = range.location + indent
                let markerEnd = markerStart + level + 1
                self.markdownMarkers.insert(integersIn: markerStart..<markerEnd)
                font = NSFont.boldSystemFont(ofSize: bodyFont.pointSize + (level == 1 ? 5 : 2))
                storage.addAttribute(.font, value: font, range: range)
                inlineRange = NSRange(location: markerEnd, length: NSMaxRange(range) - markerEnd)
            }
            self.styleInlineMarkdown(source.substring(with: inlineRange), at: inlineRange.location, font: font, storage: storage)
        }
        storage.endEditing()
        updateMarkerVisibility()
    }

    private func styleInlineMarkdown(_ text: String, at offset: Int, font: NSFont, storage: NSTextStorage) {
        let hasHighlight = text.contains("==")
        guard hasHighlight || text.contains(where: { $0 == "*" || $0 == "_" || $0 == "`" || $0 == "~" }),
              let parsed = try? AttributedString(markdown: text, options: Self.inlineOptions) else { return }
        let manager = NSFontManager.shared
        let styles: [InlinePresentationIntent] = [.stronglyEmphasized, .emphasized, .strikethrough, .code]
        var spans: [(range: NSRange, style: InlinePresentationIntent)] = []
        var open: [InlinePresentationIntent: NSRange] = [:]
        var visibleText = IndexSet()
        for run in parsed.runs {
            guard let position = run.markdownSourcePosition, let sourceRange = Range(position, in: text) else { continue }
            let range = NSRange(sourceRange, in: text)
            let intent = run.inlinePresentationIntent ?? []
            let isBold = intent.contains(.stronglyEmphasized)
            let isItalic = intent.contains(.emphasized)
            let isCode = intent.contains(.code)
            if hasHighlight && !isCode {
                visibleText.insert(integersIn: range.location..<NSMaxRange(range))
            }
            for style in styles {
                if style == .code, isCode {
                    spans.append((range, style))
                } else if intent.contains(style) {
                    open[style] = open[style].map { NSUnionRange($0, range) } ?? range
                } else if let finished = open.removeValue(forKey: style) {
                    spans.append((finished, style))
                }
            }
            let storedRange = NSRange(location: offset + range.location, length: range.length)
            if isCode {
                storage.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .backgroundColor: NSColor.labelColor.withAlphaComponent(0.08)
                ], range: storedRange)
            } else if isBold || isItalic {
                var styledFont = font
                if isBold { styledFont = manager.convert(styledFont, toHaveTrait: .boldFontMask) }
                if isItalic { styledFont = manager.convert(styledFont, toHaveTrait: .italicFontMask) }
                storage.addAttribute(.font, value: styledFont, range: storedRange)
            }
            if intent.contains(.strikethrough) {
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: storedRange)
            }
        }
        for style in styles {
            if let range = open[style] { spans.append((range, style)) }
        }

        let source = text as NSString
        var markers = hasHighlight ? Self.highlightMarkers(text, source: source, visibleText: visibleText) : IndexSet()
        for span in spans.sorted(by: { $0.range.length < $1.range.length }) {
            var start = span.range.location
            var end = NSMaxRange(span.range)
            // Innermost emphasis consumes its delimiters first.
            while start > 0 && markers.contains(start - 1) { start -= 1 }
            while markers.contains(end) { end += 1 }
            guard start > 0, end < source.length else { continue }
            let marker = source.character(at: start - 1)
            let width: Int
            switch span.style {
            case .code, .strikethrough:
                guard marker == (span.style == .code ? 96 : 126) else { continue }
                var left = start
                var right = end
                while left > 0 && source.character(at: left - 1) == marker { left -= 1 }
                while right < source.length && source.character(at: right) == marker { right += 1 }
                width = start - left
                guard width == right - end, span.style == .code || width <= 2 else { continue }
            default:
                guard marker == 42 || marker == 95 else { continue }
                width = span.style == .stronglyEmphasized ? 2 : 1
            }
            let opening = start - width
            guard opening >= 0, end + width <= source.length,
                  (opening..<start).allSatisfy({ source.character(at: $0) == marker }),
                  (end..<end + width).allSatisfy({ source.character(at: $0) == marker }) else { continue }
            markers.insert(integersIn: opening..<start)
            markers.insert(integersIn: end..<end + width)
        }
        for range in markers.rangeView {
            markdownMarkers.insert(integersIn: offset + range.lowerBound..<offset + range.upperBound)
        }
    }

    private static func highlightMarkers(_ text: String, source: NSString, visibleText: IndexSet) -> IndexSet {
        var markers = IndexSet()
        var opening: (range: NSRange, escaped: Bool)?
        highlightDelimiter.enumerateMatches(in: text, range: NSRange(location: 0, length: source.length)) { match, _, _ in
            guard let range = match?.range, visibleText.contains(integersIn: range.location..<NSMaxRange(range)) else { return }
            var escape = range.location
            while escape > 0, source.character(at: escape - 1) == 92 { escape -= 1 }
            let escaped = !(range.location - escape).isMultiple(of: 2)
            guard let start = opening else {
                opening = (range, escaped)
                return
            }
            // Imported annotation markers are handled separately by the reader.
            let suffix = NSMaxRange(range)
            if !start.escaped, !escaped,
               suffix + 2 > source.length || source.substring(with: NSRange(location: suffix, length: 2)) != "{#" {
                let endOfOpening = NSMaxRange(start.range)
                markers.insert(integersIn: (endOfOpening - 2)..<endOfOpening)
                markers.insert(integersIn: range.location..<(range.location + 2))
            }
            opening = nil
        }
        return markers
    }

    func updateMarkerVisibility(editing: Bool? = nil) {
        guard markdownPresentationEnabled, !hasMarkedText(), let layoutManager else { return }
        let selection = selectedRange()
        var hidden = markdownMarkers
        if (editing ?? (window?.firstResponder === self)), selection.length == 0,
           let editing = markdownMarkers.rangeView.first(where: {
               $0.lowerBound < selection.location && selection.location < $0.upperBound
           }) {
            hidden.remove(integersIn: editing)
        }
        let changed = hiddenMarkdownMarkers.symmetricDifference(hidden)
        hiddenMarkdownMarkers = hidden
        let length = (string as NSString).length
        for range in changed.rangeView where range.lowerBound < length {
            let marker = NSRange(location: range.lowerBound, length: min(range.upperBound, length) - range.lowerBound)
            // A delimiter can share a glyph run with adjacent text.
            let characters = (string as NSString).lineRange(for: marker)
            layoutManager.invalidateGlyphs(forCharacterRange: characters, changeInLength: 0, actualCharacterRange: nil)
        }
    }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
                       font: NSFont, forGlyphRange glyphRange: NSRange) -> Int {
        guard !hiddenMarkdownMarkers.isEmpty else { return 0 }
        var visibleProperties = Array(UnsafeBufferPointer(start: properties, count: glyphRange.length))
        var changed = false
        for index in visibleProperties.indices where hiddenMarkdownMarkers.contains(characterIndexes[index]) {
            visibleProperties[index].insert(.null)
            changed = true
        }
        guard changed else { return 0 }
        visibleProperties.withUnsafeBufferPointer { buffer in
            layoutManager.setGlyphs(glyphs, properties: buffer.baseAddress!, characterIndexes: characterIndexes,
                                    font: font, forGlyphRange: glyphRange)
        }
        return glyphRange.length
    }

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
