import AppKit
import PDFKit
import SwiftUI

struct CapturePDFView: NSViewRepresentable {
    let document: PDFDocument
    let annotations: [ReaderAnnotation]
    let jump: ReaderAnnotationJump?
    let selectionChanged: (ReaderAnchor?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.delegate = context.coordinator
        view.displayMode = .singlePageContinuous
        view.document = document
        view.autoScales = true
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.selectionDidChange(_:)),
                                               name: .PDFViewSelectionChanged, object: view)
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        let coordinator = context.coordinator
        coordinator.selectionChanged = selectionChanged
        if view.document?.documentURL != document.documentURL {
            view.document = document
            coordinator.annotations = nil
        }
        guard let loaded = view.document else { return }
        if coordinator.annotations != annotations {
            coordinator.annotations = annotations
            view.highlightedSelections = annotations.compactMap { annotation in
                let selection = Self.selection(for: annotation, in: loaded)
                selection?.color = annotation.color
                return selection
            }
        }
        if let jump, jump.token != coordinator.lastJump {
            coordinator.lastJump = jump.token
            if let target = Self.selection(for: jump.annotation, in: loaded) {
                view.setCurrentSelection(target, animate: false)
                view.scrollSelectionToVisible(nil)
            }
        }
    }

    static func selection(for annotation: ReaderAnnotation, in document: PDFDocument) -> PDFSelection? {
        guard let anchor = annotation.anchor, let index = anchor.page, (0..<document.pageCount).contains(index),
              let page = document.page(at: index), let source = page.string,
              let range = anchor.resolved(in: source), range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location else { return nil }
        return page.selection(for: range)
    }

    final class Coordinator: NSObject, PDFViewDelegate {
        var annotations: [ReaderAnnotation]?
        var lastJump: UUID?
        var selectionChanged: ((ReaderAnchor?) -> Void)?

        @objc func selectionDidChange(_ notification: Notification) {
            let anchor = (notification.object as? PDFView).flatMap(Self.anchor(in:))
            // AppKit can post selection changes during a SwiftUI update.
            DispatchQueue.main.async { [weak self] in self?.selectionChanged?(anchor) }
        }

        static func anchor(in view: PDFView) -> ReaderAnchor? {
            // shortcut: Store one page and contiguous range per annotation, revisit for multipage selections.
            guard let document = view.document, let selection = view.currentSelection,
                  selection.pages.count == 1, let page = selection.pages.first,
                  selection.numberOfTextRanges(on: page) == 1, let source = page.string else { return nil }
            let index = document.index(for: page)
            guard (0..<document.pageCount).contains(index) else { return nil }
            return ReaderAnchor(page: index, range: selection.range(at: 0, on: page), source: source)
        }

        func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
            if ContentExtraction.isWebURL(url) { NSWorkspace.shared.open(url) }
        }
    }
}

struct CaptureArticleView: NSViewRepresentable {
    let text: String
    let annotations: [ReaderAnnotation]
    let jump: ReaderAnnotationJump?
    let selectionChanged: (ReaderAnchor?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 4, height: 6)
        view.setAccessibilityLabel("Saved article")
        view.delegate = context.coordinator
        scroll.drawsBackground = false
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, let storage = view.textStorage else { return }
        let coordinator = context.coordinator
        coordinator.selectionChanged = selectionChanged
        if view.string != text || coordinator.annotations != annotations {
            let sameText = view.string == text
            let previous = view.selectedRange()
            let attributed = NSMutableAttributedString(string: text, attributes: [
                .font: NSFont.preferredFont(forTextStyle: .body),
                .foregroundColor: NSColor.labelColor
            ])
            for annotation in annotations {
                guard let anchor = annotation.anchor, anchor.page == nil,
                      let range = anchor.resolved(in: text) else { continue }
                attributed.addAttribute(.backgroundColor, value: annotation.color, range: range)
            }
            storage.setAttributedString(attributed)
            if sameText { view.setSelectedRange(previous) }
            coordinator.annotations = annotations
        }
        if let jump, jump.token != coordinator.lastJump {
            coordinator.lastJump = jump.token
            if let anchor = jump.annotation.anchor, anchor.page == nil, let range = anchor.resolved(in: text) {
                view.setSelectedRange(range)
                view.scrollRangeToVisible(range)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var annotations: [ReaderAnnotation]?
        var lastJump: UUID?
        var selectionChanged: ((ReaderAnchor?) -> Void)?

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            let anchor = ReaderAnchor(page: nil, range: view.selectedRange(), source: view.string)
            DispatchQueue.main.async { [weak self] in self?.selectionChanged?(anchor) }
        }
    }
}
