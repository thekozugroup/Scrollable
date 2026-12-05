import AppKit
import SwiftUI

struct ReaderNoteSurface: NSViewRepresentable {
    let text: String
    let label: String
    let annotations: [ReaderAnnotation]
    let jump: ReaderAnnotationJump?
    let selectionChanged: (ReaderAnchor?) -> Void
    var inlineImage: Data?
    var managedImage: URL?
    var imageVault: URL?
    var importedFromResurf = false
    @Environment(\.readerHighlightAction) private var highlightAction

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        Self.makeScrollView(coordinator: context.coordinator)
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        update(scroll, coordinator: context.coordinator)
    }

    static func makeScrollView(coordinator: Coordinator) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 4, height: 6)
        view.delegate = coordinator
        scroll.drawsBackground = false
        return scroll
    }

    func update(_ scroll: NSScrollView, coordinator: Coordinator) {
        guard let view = scroll.documentView as? NSTextView, let layout = view.layoutManager else { return }
        view.setAccessibilityLabel(label)
        coordinator.selectionChanged = selectionChanged
        coordinator.highlightAction = highlightAction

        let width = max(1, floor(scroll.contentSize.width - view.textContainerInset.width * 2 - (view.textContainer?.lineFragmentPadding ?? 0) * 2))
        let hasInline = InlineNoteImage.hasMarker(text)
        let importedHighlights = annotations.filter { $0.sourceId != nil }
        let updatedSource = coordinator.imageSource != inlineImage || coordinator.imageURL != managedImage
            || coordinator.imageVault != imageVault || (hasInline && coordinator.source != text && coordinator.image == nil)
        let changed = coordinator.source != text || coordinator.importedHighlights != importedHighlights || updatedSource
            || hasInline && coordinator.imageWidth != width
        if changed {
            if updatedSource {
                coordinator.imageSource = inlineImage
                coordinator.imageURL = managedImage
                coordinator.imageVault = imageVault
                let data = inlineImage ?? managedImage.flatMap { url in imageVault.flatMap { InlineNoteImage.managedData(url, vault: $0) } }
                coordinator.image = data.flatMap(InlineNoteImage.raster)
            }
            let (rendered, importedRanges) = Self.renderImportedHighlights(
                text, annotations: importedHighlights, image: coordinator.image, availableWidth: width,
                imported: importedFromResurf
            )
            let selection = view.string == rendered.string ? view.selectedRanges : []
            view.textStorage?.setAttributedString(rendered)
            if !selection.isEmpty { view.selectedRanges = selection }
            coordinator.source = text
            coordinator.importedHighlights = importedHighlights
            coordinator.importedRanges = importedRanges
            coordinator.imageWidth = width
        }
        if changed || coordinator.annotations != annotations {
            // Temporary attributes leave the text, previous selection and scroll position intact.
            let full = NSRange(location: 0, length: (view.string as NSString).length)
            if full.length > 0 { layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full) }
            for annotation in annotations {
                guard let anchor = annotation.anchor, anchor.page == nil,
                      let range = coordinator.importedRanges[annotation.id] ?? anchor.resolved(in: view.string) else { continue }
                layout.addTemporaryAttribute(.backgroundColor, value: annotation.color, forCharacterRange: range)
            }
            coordinator.annotations = annotations
        }
        if let jump, jump.token != coordinator.lastJump {
            coordinator.lastJump = jump.token
            if let anchor = jump.annotation.anchor, anchor.page == nil,
               let range = coordinator.importedRanges[jump.annotation.id] ?? anchor.resolved(in: view.string) {
                view.setSelectedRange(range)
                view.scrollRangeToVisible(range)
            }
        }
    }

    private static func renderImportedHighlights(
        _ text: String, annotations: [ReaderAnnotation], image: CGImage?, availableWidth: CGFloat, imported: Bool
    ) -> (NSAttributedString, [String: NSRange]) {
        guard imported, text.contains("=={#") else {
            return (render(text, image: image, availableWidth: availableWidth), [:])
        }
        let original = text as NSString
        let matches = importedHighlightPattern.matches(in: text, range: NSRange(location: 0, length: original.length))
        let counts = Dictionary(grouping: matches, by: { original.substring(with: $0.range(at: 2)).lowercased() })
        let source = NSMutableString(string: text)
        var markers: [(String, ReaderAnnotation)] = []
        for match in matches.reversed() {
            let id = original.substring(with: match.range(at: 2)).lowercased()
            let quote = original.substring(with: match.range(at: 1))
            if counts[id]?.count == 1,
               let annotation = annotations.first(where: { $0.sourceId?.lowercased() == id && $0.quote == quote }) {
                let marker = "SCROLLABLE\(UUID().uuidString)ANCHOR"
                source.replaceCharacters(in: match.range, with: quote + marker)
                markers.append((marker, annotation))
            } else {
                source.replaceCharacters(in: match.range, with: quote)
            }
        }
        let rendered = render(source as String, image: image, availableWidth: availableWidth)
        guard !markers.isEmpty else { return (rendered, [:]) }
        let cleaned = NSMutableAttributedString(attributedString: rendered)
        let visible = rendered.string as NSString
        let found = markers.compactMap { marker, annotation -> (NSRange, ReaderAnnotation)? in
            let range = visible.range(of: marker, options: .literal)
            return range.location == NSNotFound ? nil : (range, annotation)
        }.sorted { $0.0.location < $1.0.location }
        var removed = 0
        var ranges: [String: NSRange] = [:]
        for (range, annotation) in found {
            let marker = NSRange(location: range.location - removed, length: range.length)
            let quote = annotation.quote ?? ""
            let length = quote.utf16.count
            if marker.location >= length {
                let preceding = NSRange(location: marker.location - length, length: length)
                if (cleaned.string as NSString).substring(with: preceding) == quote {
                    ranges[annotation.id] = preceding
                }
            }
            cleaned.deleteCharacters(in: marker)
            removed += range.length
        }
        return (cleaned, ranges)
    }

    // Build 144 saves inline quotes with their source UUID.
    private static let importedHighlightPattern = try! NSRegularExpression(
        pattern: #"==((?:(?!==)[^\r\n])+)==\{#([a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12})\}"#
    )

    static func render(_ source: String, image: CGImage? = nil, availableWidth: CGFloat = 500) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let body = NSFont.preferredFont(forTextStyle: .body)
        let blocks = source.components(separatedBy: "\n\n")
        for (index, block) in blocks.enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n\n", attributes: [.font: body])) }
            let lines = block.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
            if lines.contains(where: { InlineNoteImage.width(for: $0) != nil }) {
                for (lineIndex, line) in lines.enumerated() {
                    if lineIndex > 0 { result.append(NSAttributedString(string: "\n", attributes: [.font: body])) }
                    if let width = InlineNoteImage.width(for: line) {
                        result.append(inlineAttachment(image, width: width, availableWidth: availableWidth))
                    } else {
                        result.append(render(line))
                    }
                }
                continue
            }
            let marks = block.prefix(while: { $0 == "#" }).count
            let heading = (1...6).contains(marks) && block.dropFirst(marks).first == " " && !block.contains(where: \.isNewline)
            let input = heading ? String(block.dropFirst(marks + 1)) : block
            let font = heading ? NSFont.boldSystemFont(ofSize: body.pointSize + (marks == 1 ? 5 : 2)) : body
            let parsed = (try? AttributedString(markdown: input, options: options)) ?? AttributedString(input)
            for run in parsed.runs {
                let traits = run.inlinePresentationIntent ?? []
                var runFont = traits.contains(.code) ? NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular) : font
                if traits.contains(.stronglyEmphasized) {
                    runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .boldFontMask)
                }
                if traits.contains(.emphasized) {
                    runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .italicFontMask)
                }
                var attributes: [NSAttributedString.Key: Any] = [.font: runFont, .foregroundColor: NSColor.labelColor]
                if traits.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
                if let link = run.link, ContentExtraction.isWebURL(link) { attributes[.link] = link }
                result.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: attributes))
            }
        }
        return result
    }

    private static func inlineAttachment(_ raster: CGImage?, width: InlineNoteImage.Width, availableWidth: CGFloat) -> NSAttributedString {
        let attachment = NSTextAttachment()
        let image: NSImage
        if let raster {
            let naturalWidth = CGFloat(raster.width), naturalHeight = CGFloat(raster.height)
            let targetWidth = min(naturalWidth, max(1, availableWidth * width.fraction))
            let scale = min(targetWidth / naturalWidth, 1100 / naturalHeight)
            image = NSImage(cgImage: raster, size: NSSize(width: naturalWidth * scale, height: naturalHeight * scale))
        } else {
            image = NSImage(systemSymbolName: "photo", accessibilityDescription: "Image unavailable") ?? NSImage(size: NSSize(width: 18, height: 18))
        }
        attachment.attachmentCell = NSTextAttachmentCell(imageCell: image)
        return NSAttributedString(attachment: attachment)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var source: String?
        var imageSource: Data?
        var imageURL: URL?
        var imageVault: URL?
        var image: CGImage?
        var imageWidth: CGFloat?
        var annotations: [ReaderAnnotation] = []
        var importedHighlights: [ReaderAnnotation] = []
        var importedRanges: [String: NSRange] = [:]
        var lastJump: UUID?
        var selectionChanged: ((ReaderAnchor?) -> Void)?

        var highlightAction: ((ReaderAnchor) -> Void)?
        private var menuAnchor: ReaderAnchor?

        func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
            let range = view.selectedRange()
            menuAnchor = nil
            guard highlightAction != nil, NSLocationInRange(charIndex, range),
                  let anchor = ReaderAnchor(page: nil, range: range, source: view.string) else { return menu }
            menuAnchor = anchor
            let item = NSMenuItem(title: "Highlight", action: #selector(highlightSelection), keyEquivalent: "")
            item.target = self
            menu.insertItem(item, at: 0)
            return menu
        }

        @objc private func highlightSelection() {
            guard let menuAnchor else { return }
            self.menuAnchor = nil
            highlightAction?(menuAnchor)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            // Offsets refer to rendered UTF-16 text, including the visible Markdown link label.
            let anchor = ReaderAnchor(page: nil, range: view.selectedRange(), source: view.string)
            DispatchQueue.main.async { [weak self] in self?.selectionChanged?(anchor) }
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            if let url = link as? URL, ContentExtraction.isWebURL(url) { NSWorkspace.shared.open(url) }
            return true
        }
    }
}
