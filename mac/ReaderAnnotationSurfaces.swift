import AppKit
import CryptoKit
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
    var vault: URL? = nil
    @StateObject private var controls = PDFReaderControls()
    @State private var pageText = "1"
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 8) {
            CapturePDFView(document: document, annotations: annotations, jump: jump,
                           selectionChanged: selectionChanged, controls: controls, vault: vault)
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
    var vault: URL? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        context.coordinator.sourceURL = document.documentURL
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
        let sourceURL = document.documentURL
        let expectedHash = annotations.lazy.compactMap(\.pdfSourceSHA256).first
        let sourceIdentity = (expectedHash == nil ? nil : sourceURL).flatMap {
            try? $0.resourceValues(forKeys: [.contentModificationDateKey, .fileResourceIdentifierKey, .fileSizeKey])
        }
        let identifier = sourceIdentity?.fileResourceIdentifier as? NSObject
        if coordinator.sourceURL != sourceURL || coordinator.modified != sourceIdentity?.contentModificationDate
            || coordinator.fileIdentifier != identifier || coordinator.fileSize != sourceIdentity?.fileSize
            || coordinator.expectedHash != expectedHash || view.document == nil {
            coordinator.sourceURL = sourceURL
            coordinator.modified = sourceIdentity?.contentModificationDate
            coordinator.fileIdentifier = identifier
            coordinator.fileSize = sourceIdentity?.fileSize
            coordinator.expectedHash = expectedHash
            coordinator.verifiedHash = nil
            if let sourceURL, let expectedHash, let vault,
               let verified = Self.verifiedOriginal(at: sourceURL, in: vault, expectedHash: expectedHash) {
                view.document = verified
                coordinator.verifiedHash = expectedHash
            } else {
                view.document = document
            }
            coordinator.annotations = nil
            controls?.cancel()
            controls?.attach(view)
        }
        guard let loaded = view.document else { return }
        if coordinator.annotations != annotations {
            coordinator.annotations = annotations
            view.highlightedSelections = annotations.compactMap { annotation in
                let selection = Self.selection(for: annotation, in: loaded, verifiedHash: coordinator.verifiedHash)
                selection?.color = annotation.color
                return selection
            }
        }
        if let jump, jump.token != coordinator.lastJump {
            coordinator.lastJump = jump.token
            if let target = Self.selection(for: jump.annotation, in: loaded, verifiedHash: coordinator.verifiedHash) {
                view.setCurrentSelection(target, animate: false)
                view.scrollSelectionToVisible(nil)
            }
        }
    }

    static func verifiedOriginal(at url: URL, in vault: URL, expectedHash: String) -> PDFDocument? {
        // shortcut: Keep large PDFs on the URL-backed reader path.
        let limit = 32 * 1024 * 1024
        let directory = vault.resolvingSymlinksInPath().appendingPathComponent("files", isDirectory: true)
        let name = url.lastPathComponent
        guard url.isFileURL, url.deletingLastPathComponent().standardizedFileURL.path == directory.path,
              !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { return nil }
        let parent = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard parent >= 0 else { return nil }
        defer { close(parent) }
        let fd = openat(parent, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var status = stat()
        guard fstat(fd, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              status.st_size > 0, status.st_size <= limit,
              let data = try? file.read(upToCount: limit + 1), data.count == status.st_size else { return nil }
        let actualHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return actualHash == expectedHash ? PDFDocument(data: data) : nil
    }

    static func selection(
        for annotation: ReaderAnnotation, in document: PDFDocument, verifiedHash: String? = nil
    ) -> PDFSelection? {
        guard let anchor = annotation.anchor, let index = anchor.page, (0..<document.pageCount).contains(index),
              let page = document.page(at: index), let source = page.string else { return nil }
        if let range = anchor.resolved(in: source), range.location < page.numberOfCharacters,
           range.length <= page.numberOfCharacters - range.location {
            return page.selection(for: range)
        }
        guard let verifiedHash, annotation.pdfSourceSHA256 == verifiedHash,
              let rectangles = annotation.pdfRects, !rectangles.isEmpty,
              page.rotation == 0, page.bounds(for: .mediaBox) == page.bounds(for: .cropBox)
        else { return nil }
        let bounds = page.bounds(for: .cropBox)
        guard bounds.origin == .zero, bounds.width > 0, bounds.height > 0,
              rectangles.allSatisfy({ rect in
                  rect.pageIndex == index && rect.x >= 0 && rect.y >= 0 && rect.width > 0 && rect.height > 0
                    && rect.x + rect.width <= 1 && rect.y + rect.height <= 1
              }) else { return nil }
        let expected = rectangles.map { rect in
            CGRect(x: rect.x * bounds.width, y: rect.y * bounds.height,
                   width: rect.width * bounds.width, height: rect.height * bounds.height)
        }
        let text = source as NSString
        var offset = 0
        var match: PDFSelection?
        while offset < text.length {
            let range = text.range(of: anchor.quote, options: .literal,
                                   range: NSRange(location: offset, length: text.length - offset))
            if range.location == NSNotFound { break }
            offset = range.location + 1
            guard NSMaxRange(range) <= page.numberOfCharacters,
                  text.rangeOfComposedCharacterSequences(for: range) == range,
                  let selection = page.selection(for: range) else { continue }
            let actual = selection.selectionsByLine().map { $0.bounds(for: page) }
            if actual.count == expected.count && zip(actual, expected).allSatisfy({ pair in
                let (a, b) = pair
                return abs(a.minX - b.minX) <= 0.5 && abs(a.minY - b.minY) <= 0.5
                    && abs(a.maxX - b.maxX) <= 0.5 && abs(a.maxY - b.maxY) <= 0.5
            }) {
                if match != nil { return nil }
                match = selection
            }
        }
        return match
    }

    final class Coordinator: NSObject, PDFViewDelegate {
        weak var controls: PDFReaderControls?
        @objc func pageDidChange(_ notification: Notification) { DispatchQueue.main.async { [weak self] in self?.controls?.update() } }
        var annotations: [ReaderAnnotation]?
        var sourceURL: URL?
        var modified: Date?
        var fileIdentifier: NSObject?
        var fileSize: Int?
        var expectedHash: String?
        var verifiedHash: String?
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
    var scrollChanged: ((Bool) -> Void)? = nil
    var edgeHoverChanged: ((Bool) -> Void)? = nil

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
        if scrollChanged != nil {
            scroll.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.scrolled(_:)),
                                                   name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        }
        if edgeHoverChanged != nil {
            context.coordinator.scroll = scroll
            context.coordinator.mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseExited]) {
                [weak coordinator = context.coordinator] event in
                coordinator?.trackPointer(event)
                return event
            }
            DispatchQueue.main.async { [weak scroll] in scroll?.window?.acceptsMouseMovedEvents = true }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, let storage = view.textStorage else { return }
        let coordinator = context.coordinator
        coordinator.selectionChanged = selectionChanged
        coordinator.scrollChanged = scrollChanged
        coordinator.edgeHoverChanged = edgeHoverChanged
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

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        if let monitor = coordinator.mouseMonitor { NSEvent.removeMonitor(monitor) }
        NotificationCenter.default.removeObserver(coordinator, name: NSView.boundsDidChangeNotification,
                                                  object: scroll.contentView)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var serif: Bool?
        var pointSize: Int?
        var annotations: [ReaderAnnotation]?
        var lastJump: UUID?
        var selectionChanged: ((ReaderAnchor?) -> Void)?
        var scrollChanged: ((Bool) -> Void)?
        var edgeHoverChanged: ((Bool) -> Void)?
        var mouseMonitor: Any?
        weak var scroll: NSScrollView?
        private var lastOffset = CGFloat.zero

        func trackPointer(_ event: NSEvent) {
            guard let scroll, let window = scroll.window, event.window === window,
                  event.type == .mouseMoved else {
                edgeHoverChanged?(false)
                return
            }
            let point = scroll.convert(event.locationInWindow, from: nil)
            let bounds = scroll.bounds
            edgeHoverChanged?(bounds.contains(point)
                              && min(point.y - bounds.minY, bounds.maxY - point.y) < 36)
        }

        @objc func scrolled(_ notification: Notification) {
            guard let clip = notification.object as? NSClipView,
                  let document = clip.documentView, document.isFlipped else { return }
            let offset = clip.bounds.minY
            let end = max(0, document.frame.height - clip.bounds.height)
            let delta = offset - lastOffset
            guard abs(delta) >= 1 || offset <= 1 || offset >= end - 1 else { return }
            lastOffset = offset
            let show = offset <= 1 || offset >= end - 1 || delta < 0
            DispatchQueue.main.async { [weak self] in self?.scrollChanged?(show) }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            let anchor = ReaderAnchor(page: nil, range: view.selectedRange(), source: view.string)
            DispatchQueue.main.async { [weak self] in self?.selectionChanged?(anchor) }
        }
    }
}
