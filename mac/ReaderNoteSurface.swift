import AppKit
import SwiftUI

struct ReaderNoteSurface: NSViewRepresentable {
    let text: String
    let label: String
    let annotations: [ReaderAnnotation]
    let jump: ReaderAnnotationJump?
    let selectionChanged: (ReaderAnchor?) -> Void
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

        let changed = coordinator.source != text
        if changed {
            view.textStorage?.setAttributedString(Self.render(text))
            coordinator.source = text
        }
        if changed || coordinator.annotations != annotations {
            // Temporary attributes leave the text, previous selection and scroll position intact.
            let full = NSRange(location: 0, length: (view.string as NSString).length)
            if full.length > 0 { layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full) }
            for annotation in annotations {
                guard let anchor = annotation.anchor, anchor.page == nil,
                      let range = anchor.resolved(in: view.string) else { continue }
                layout.addTemporaryAttribute(.backgroundColor, value: annotation.color, forCharacterRange: range)
            }
            coordinator.annotations = annotations
        }
        if let jump, jump.token != coordinator.lastJump {
            coordinator.lastJump = jump.token
            if let anchor = jump.annotation.anchor, anchor.page == nil, let range = anchor.resolved(in: view.string) {
                view.setSelectedRange(range)
                view.scrollRangeToVisible(range)
            }
        }
    }

    static func render(_ source: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let body = NSFont.preferredFont(forTextStyle: .body)
        let blocks = source.components(separatedBy: "\n\n")
        for (index, block) in blocks.enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n\n", attributes: [.font: body])) }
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

    final class Coordinator: NSObject, NSTextViewDelegate {
        var source: String?
        var annotations: [ReaderAnnotation] = []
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
