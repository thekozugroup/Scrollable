import AppKit
import PDFKit
import SwiftUI

@MainActor
final class PDFReaderControls: ObservableObject {
    weak var view: PDFView?
    @Published var page = 1
    @Published var count = 0
    @Published var zoom = 100
    @Published var query = ""
    @Published var searchOpen = false
    @Published var matchIndex = 0
    @Published var matchCount = 0
    private var matches: [PDFSelection] = []

    func attach(_ view: PDFView) {
        self.view = view
        count = view.document?.pageCount ?? 0
        update()
    }
    func update() {
        guard let view, let document = view.document else { return }
        count = document.pageCount
        if let current = view.currentPage { page = document.index(for: current) + 1 }
        zoom = Int((view.scaleFactor * 100).rounded())
    }
    func go(_ number: Int) {
        guard let view, let document = view.document, (1...document.pageCount).contains(number), let page = document.page(at: number - 1) else { return }
        view.go(to: page)
        update()
    }
    func scale(_ factor: CGFloat) { guard let view else { return }; view.autoScales = false; view.scaleFactor = max(view.minScaleFactor, min(view.maxScaleFactor, view.scaleFactor * factor)); update() }
    func actualSize() { guard let view else { return }; view.autoScales = false; view.scaleFactor = 1; update() }
    func fitPage() { view?.autoScales = true; update() }
    func fitWidth() { guard let view, let page = view.currentPage else { return }; view.autoScales = false; let width = page.bounds(for: view.displayBox).width; guard width > 0 else { return }; view.scaleFactor = max(view.minScaleFactor, min(view.maxScaleFactor, view.bounds.width / width)); update() }
    func search() {
        guard let document = view?.document, !query.isEmpty else { matches = []; matchIndex = 0; matchCount = 0; return }
        matches = document.findString(query, withOptions: [.caseInsensitive])
        matchCount = matches.count
        matchIndex = matches.isEmpty ? 0 : 1
        showMatch()
    }
    func next() { guard matchIndex < matchCount else { return }; matchIndex += 1; showMatch() }
    func previous() { guard matchIndex > 1 else { return }; matchIndex -= 1; showMatch() }
    func cancel() { searchOpen = false; query = ""; matches = []; matchIndex = 0; matchCount = 0; view?.clearSelection() }
    private func showMatch() {
        guard let view, matchIndex > 0, matchIndex <= matches.count else { return }
        let selection = matches[matchIndex - 1]
        view.setCurrentSelection(selection, animate: false)
        view.scrollSelectionToVisible(nil)
        if let page = selection.pages.first { view.go(to: page) }
        update()
    }
}

struct PDFReader: View {
    let document: PDFDocument
    let annotations: [ReaderAnnotation]
    let jump: ReaderAnnotationJump?
    let selectionChanged: (ReaderAnchor?) -> Void
    @StateObject private var controls = PDFReaderControls()
    @State private var pageText = "1"
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 8) {
            CapturePDFView(document: document, annotations: annotations, jump: jump, selectionChanged: selectionChanged, controls: controls)
            HStack {
                Button("Previous page", systemImage: "chevron.left") { controls.go(controls.page - 1) }.disabled(controls.page <= 1)
                Text("Page")
                TextField("Go to page", text: $pageText).frame(width: 45).onSubmit { if let page = Int(pageText) { controls.go(page) }; pageText = String(controls.page) }
                Text("of \(controls.count)")
                Button("Next page", systemImage: "chevron.right") { controls.go(controls.page + 1) }.disabled(controls.page >= controls.count)
                Divider().frame(height: 20)
                Button("Zoom out", systemImage: "minus") { controls.scale(1 / 1.2) }
                Button("\(controls.zoom)%") { controls.actualSize() }.help("Actual size")
                Button("Zoom in", systemImage: "plus") { controls.scale(1.2) }
                Menu("Fit") { Button("Fit page") { controls.fitPage() }; Button("Fit width") { controls.fitWidth() } }
                Spacer()
                Button("Find in PDF", systemImage: "magnifyingglass") { controls.searchOpen = true; searchFocused = true }.keyboardShortcut("f", modifiers: .command)
            }.labelStyle(.iconOnly)
            if controls.searchOpen {
                HStack {
                    TextField("Find in PDF", text: $controls.query).focused($searchFocused).onSubmit { controls.search() }
                    Text("\(controls.matchIndex) of \(controls.matchCount)")
                    Button("Previous match", systemImage: "chevron.up") { controls.previous() }.disabled(controls.matchIndex <= 1)
                    Button("Next match", systemImage: "chevron.down") { controls.next() }.disabled(controls.matchIndex >= controls.matchCount)
                    Button("Close search", systemImage: "xmark") { controls.cancel() }.keyboardShortcut(.cancelAction)
                }.labelStyle(.iconOnly)
            }
        }
        .onChange(of: controls.page) { _, page in pageText = String(page) }
    }
}

struct CapturePDFView: NSViewRepresentable {
    let document: PDFDocument
    let annotations: [ReaderAnnotation]
    let jump: ReaderAnnotationJump?
    let selectionChanged: (ReaderAnchor?) -> Void
    var controls: PDFReaderControls? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.delegate = context.coordinator
        view.displayMode = .singlePageContinuous
        view.document = document
        view.autoScales = true
        controls?.attach(view)
        context.coordinator.controls = controls
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.pageDidChange(_:)), name: .PDFViewPageChanged, object: view)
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
            controls?.cancel()
            controls?.attach(view)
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
        weak var controls: PDFReaderControls?
        @objc func pageDidChange(_ notification: Notification) { DispatchQueue.main.async { [weak self] in self?.controls?.update() } }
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

    var serif = false
    var pointSize = 16

    private var readerFont: NSFont {
        let font = NSFont.systemFont(ofSize: CGFloat(pointSize))
        guard serif, let descriptor = font.fontDescriptor.withDesign(.serif) else { return font }
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
    }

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
        if view.string != text || coordinator.annotations != annotations
            || coordinator.serif != serif || coordinator.pointSize != pointSize {
            let sameText = view.string == text
            let previous = view.selectedRange()
            let attributed = NSMutableAttributedString(string: text, attributes: [
                .font: readerFont,
                .foregroundColor: NSColor.labelColor
            ])
            for annotation in annotations {
                guard let anchor = annotation.anchor, anchor.page == nil,
                      let range = anchor.resolved(in: text) else { continue }
                attributed.addAttribute(.backgroundColor, value: annotation.color, range: range)
            }
            storage.setAttributedString(attributed)
            if sameText { view.setSelectedRange(previous) }
            coordinator.serif = serif
            coordinator.pointSize = pointSize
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
        var serif: Bool?
        var pointSize: Int?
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
