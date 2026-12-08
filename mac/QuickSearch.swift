import AppKit
import CryptoKit
import SwiftUI

@MainActor
final class QuickSearchController {
    private var panel: QuickSearchPanel?
    private var session = QuickSearchView.Session()
    private var library: UUID?

    func show(model: LibraryModel, query: String = "", open: @escaping (String) -> Void,
              openLibrary: @escaping () -> Void) {
        let currentLibrary = model.spaceDragLibrary
        if let panel, panel.isVisible, query.isEmpty, library == currentLibrary {
            panel.presentForTyping()
            return
        }
        panel?.close()
        if library != currentLibrary || !query.isEmpty {
            session = QuickSearchView.Session(query: query)
        }
        library = currentLibrary
        let panel = QuickSearchPanel(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 840),
                                     styleMask: .borderless, backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.title = "Quick Search"
        panel.contentView = NSHostingView(rootView: QuickSearchView(
            model: model, session: session, close: { [weak panel] in panel?.close() },
            open: { [weak panel] id in panel?.close(); open(id) },
            openLibrary: { [weak panel] in panel?.close(); openLibrary() },
            installEscapeHandler: { [weak panel] handler in panel?.clearQuery = handler }
        ))
        self.panel = panel
        panel.center()
        panel.presentForTyping()
    }
}

private final class QuickSearchPanel: NSPanel {
    var clearQuery: (() -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func presentForTyping() {
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        // SwiftUI may finish handling the URL by making its Library window key.
        DispatchQueue.main.async { [weak self] in
            guard let self, isVisible else { return }
            if !isKeyWindow { makeKeyAndOrderFront(nil) }
            if (firstResponder as? NSTextView)?.hasMarkedText() != true,
               let initialFirstResponder {
                makeFirstResponder(initialFirstResponder)
            }
        }
    }

    override func close() {
        clearQuery = nil
        makeFirstResponder(nil)
        super.close()
        contentView = nil
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53,
           event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
           (firstResponder as? NSTextView)?.hasMarkedText() != true {
            if clearQuery?() != true { close() }
        } else {
            super.sendEvent(event)
        }
    }
}

private struct QuickSearchView: View {
    final class Session: ObservableObject {
        @Published var query: String
        @Published var chips: [Chip] = []

        init(query: String = "") { self.query = query }
    }

    @ObservedObject var model: LibraryModel
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var session: Session
    let close: () -> Void
    let open: (String) -> Void
    let openLibrary: () -> Void
    let installEscapeHandler: (@escaping () -> Bool) -> Void
    @State private var hits: [Capture] = []
    @State private var destinations: [Destination] = []
    @State private var focusRevision = 0
    @State private var composing = false
    @State private var loaded: Request?
    @State private var selected: String?
    @State private var failure: String?
    @FocusState private var closeFocused: Bool

    private struct Request: Equatable {
        let vault: URL
        let query: String
        let chips: [Chip]
    }

    struct Chip: Identifiable, Equatable {
        var id = UUID()
        let title: String
        var destination: Destination?

        var displayOrder: (group: Int, label: String) {
            guard let destination else { return (4, "") }
            let group: Int
            if destination.filterGroup == "facet" || destination.id == "type:code" {
                group = 3
            } else {
                switch destination.kind {
                case "space", "smart": group = 0
                case "tag": group = 1
                case "type": group = 2
                case "color": return (5, "")
                case "date": group = 6
                case "sort": group = 8
                default: group = 7
                }
            }
            return (group, title)
        }
    }

    struct Destination: Identifiable, Equatable, Decodable {
        let id: String
        let kind: String
        let name: String
        let color: String?
        let icon: String?
        var filters: SmartSpace.Filters?

        var swatch: Color? {
            guard kind == "color" else { return nil }
            return color.flatMap { CaptureSwatch(hex: $0)?.color }
        }

        var symbol: String {
            switch kind {
            case "type":
                let captureKind = filters?.activeKinds.first ?? ""
                if captureKind == "screenshot" || ["screenshot", "screenshots"].contains(name.lowercased()) {
                    return "arrow.down.left.and.arrow.up.right"
                }
                return LibraryCaptureTypes.icon(for: captureKind)
            case "color": return "paintpalette"
            case "date": return "calendar"
            case "sort": return filters?.sort == "shuffle" ? "shuffle" : "arrow.up.arrow.down"
            case "filter":
                if filters?.pinned == true { return "pin" }
                if filters?.created_today == true { return "calendar" }
                if filters?.has_reader == true { return "doc.plaintext" }
                return "line.3.horizontal.decrease.circle"
            case "tag": return "tag"
            case "source": return "globe"
            case "smart": return icon ?? "line.3.horizontal.decrease.circle"
            default: return icon ?? "folder"
            }
        }

        var suggestionSymbol: String {
            kind == "space" || kind == "smart" ? icon ?? "folder.fill" : symbol
        }

        var filterGroup: String? {
            if kind == "source" || id == "type:screenshot" || id == "filter:reading" { return "facet" }
            return kind == "type" ? "type" : nil
        }
    }

    private struct Response: Decodable {
        let captures: [Capture]
        let destinations: [Destination]
    }

    private var request: Request {
        Request(vault: model.vault, query: session.query.trimmingCharacters(in: .whitespacesAndNewlines),
                chips: session.chips)
    }

    private var completion: Destination? {
        guard !composing, loaded == request, !request.query.isEmpty, session.chips.count < 24 else { return nil }
        return destinations.first
    }

    private var showsTextCue: Bool {
        !composing && loaded == request && request.query.count >= 2 && completion == nil && session.chips.count < 24
    }

    private var displayChips: [Chip] {
        // Swift sort is stable, so free-text and color chips retain selection order.
        session.chips.sorted {
            let first = $0.displayOrder
            let second = $1.displayOrder
            if first.group != second.group { return first.group < second.group }
            return first.label.localizedStandardCompare(second.label) == .orderedAscending
        }
    }

    private func appliedChip(_ chip: Chip) -> some View {
        HStack(spacing: 4) {
            chipIcon(chip.destination?.symbol ?? "magnifyingglass", color: chip.destination?.swatch)
            Text(chip.title)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: 160, alignment: .leading)
                .clipped()
            Button {
                session.chips.removeAll { $0.id == chip.id }
                focusRevision += 1
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Remove \(chip.title)")
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .font(.system(size: 12))
        .frame(height: 28)
        .background(.primary.opacity(0.08), in: Capsule())
    }

    private func chipIcon(_ symbol: String, color: Color?) -> some View {
        Group {
            if let color {
                Circle().fill(color).frame(width: 14, height: 14)
            } else {
                Image(systemName: symbol).font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }

    private var searchRow: some View {
        QuickSearchHeaderLayout(spacing: session.chips.isEmpty ? 10 : 6) {
            if session.chips.isEmpty {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 23))
                    .foregroundStyle(.secondary)
                    .frame(width: 26)
                    .accessibilityHidden(true)
            } else {
                ForEach(displayChips) { chip in
                    appliedChip(chip)
                }
            }
            QuickSearchField(query: $session.query, composing: $composing, suggestion: completion?.name,
                             focusRevision: focusRevision, move: moveSelection, submit: submit,
                             complete: complete, focusClose: { closeFocused = true })
                .frame(height: QuickSearchField.height)
                .overlay(alignment: .leading) {
                    if completion != nil || showsTextCue {
                        GeometryReader { geometry in
                            if let cue = QuickSearchField.cueLayout(session.query, suggestion: completion?.name,
                                                                     width: geometry.size.width) {
                                HStack(spacing: QuickSearchField.cueSpacing) {
                                    Text(cue.label)
                                        .font(.system(size: 18, weight: .semibold))
                                        .lineLimit(1)
                                        .frame(width: cue.labelWidth, alignment: .leading)
                                    if completion != nil {
                                        Text("Tab").font(.system(size: 12))
                                            .frame(width: QuickSearchField.badgeWidth, height: 18)
                                            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                                    }
                                }
                                .foregroundStyle(.tertiary)
                                .padding(.leading, cue.offset)
                                .frame(height: geometry.size.height)
                            }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            Button(action: close) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Close")
                .accessibilityHint("Keyboard shortcut: Escape")
                .focusable()
                .focused($closeFocused)
        }
        .font(.system(size: 18))
        .padding(.horizontal, 12)
    }

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                searchRow
                if loaded == request && !destinations.isEmpty {
                    TagChipLayout(spacing: 4, rowSpacing: 4) {
                        ForEach(destinations) { destination in
                            Button {
                                addChip(Chip(title: destination.name, destination: destination))
                            } label: {
                                HStack(spacing: 4) {
                                    chipIcon(destination.suggestionSymbol, color: destination.swatch)
                                    Text(destination.name)
                                }
                                .lineLimit(1)
                                .padding(.leading, 8)
                                .padding(.trailing, 10)
                                .frame(height: 28)
                                .background(.primary.opacity(0.08), in: Capsule())
                                .frame(height: 36)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(destination.name)
                            .tint(destination.color.flatMap { CaptureSwatch(hex: $0)?.color })
                            .disabled(session.chips.count >= 24)
                        }
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 12)
                    .padding(.top, -2)
                    .padding(.bottom, 14)
                } else {
                    Spacer(minLength: 0).frame(height: 4)
                }
                Divider()
                if let failure {
                    ContentUnavailableView("Could not search", systemImage: "exclamationmark.circle", description: Text(failure))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if loaded == request && hits.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 24))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(request.query.isEmpty ? "No captures yet" : "No matches")
                            .font(.system(size: 15, weight: .semibold))
                        Text(request.query.isEmpty ? "Recent captures will appear here." : "Try another title, tag, space, or URL.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .offset(y: -2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if loaded == request {
                    ScrollViewReader { scroll in
                        ScrollView {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                ForEach(hits) { hit in
                                    QuickSearchTile(capture: hit, selected: hit.id == selected,
                                                    select: { selected = hit.id }, open: { open(hit.id) })
                                        .id(hit.id)
                                }
                            }.padding(8)
                        }
                        .onChange(of: selected) { _, id in
                            if let id { scroll.scrollTo(id) }
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay(alignment: .bottomLeading) {
                Button(action: openLibrary) {
                    Image(nsImage: DockIcon.brand)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 18, height: 18)
                        .frame(width: 34, height: 34)
                        .background(
                            colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.40),
                            in: Circle()
                        )
                        .overlay { Circle().strokeBorder(.white.opacity(0.20)) }
                }
                .accessibilityLabel("Open Scrollable")
                .buttonStyle(.plain)
                .padding(8)
            }
            .frame(width: 760, height: 540)
            .background {
                if colorScheme == .dark {
                    Color(white: 30.0 / 255)
                } else {
                    Color.white.opacity(0.94).background(.regularMaterial)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(panelEdge)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.10), radius: 50, y: 26)
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.40 : 0.23),
                    radius: colorScheme == .dark ? 25 : 14, y: colorScheme == .dark ? 12 : 6)
            .offset(y: -30)
        }
        .frame(width: 1120, height: 840)
        .onAppear {
            installEscapeHandler {
                guard !session.query.isEmpty else { return false }
                session.query = ""
                focusRevision += 1
                return true
            }
        }
        .task(id: request) { await search(request) }
        .onChange(of: model.spaceDragLibrary) { _, _ in
            session.query = ""
            session.chips = []
        }
    }

    private var panelEdge: LinearGradient {
        let sides = Color.white.opacity(0.08)
        let ends = Color.white.opacity(0.24)
        let stops: [Gradient.Stop] = colorScheme == .dark ? [
            .init(color: ends, location: 0), .init(color: sides, location: 0.05),
            .init(color: sides, location: 0.95), .init(color: ends, location: 1)
        ] : [.init(color: .black.opacity(0.16), location: 0), .init(color: .black.opacity(0.16), location: 1)]
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private func addChip(_ chip: Chip) {
        guard session.chips.count < 24 else { return }
        if let id = chip.destination?.id, session.chips.contains(where: { $0.destination?.id == id }) { return }
        var chip = chip
        if chip.destination?.kind == "sort", chip.destination?.filters?.sort == "shuffle" {
            chip.destination?.filters?.seed = Int.random(in: 1...Int(Int32.max))
        }
        if let kind = chip.destination?.kind, kind == "sort" || kind == "date" {
            session.chips.removeAll { $0.destination?.kind == kind }
        }
        session.chips.append(chip)
        session.query = ""
        focusRevision += 1
    }

    private func complete() -> Bool {
        guard let completion else { return false }
        addChip(Chip(title: completion.name, destination: completion))
        return true
    }

    private func submit() {
        guard loaded == request else { return }
        if let hit = currentHit {
            open(hit.id)
        } else if !request.query.isEmpty {
            addChip(Chip(title: request.query))
        }
    }

    private var currentHit: Capture? {
        guard loaded == request else { return nil }
        return hits.first(where: { $0.id == selected }) ?? hits.first
    }

    private func moveSelection(_ delta: Int) -> Bool {
        guard loaded == request, !hits.isEmpty else { return false }
        if let selected, let index = hits.firstIndex(where: { $0.id == selected }) {
            let next = index + delta
            self.selected = next < 0 ? nil : hits[min(next, hits.count - 1)].id
        } else if delta == 3 {
            selected = hits[0].id
        } else {
            return delta == -3
        }
        return true
    }

    private func search(_ request: Request) async {
        failure = nil
        selected = nil
        do {
            if !request.query.isEmpty { try await Task.sleep(for: .milliseconds(140)) }
            var args: [String: Any] = ["query": request.query]
            var filters: [[String: Any]] = []
            for chip in request.chips {
                if var saved = chip.destination?.filters {
                    if let range = saved.created_period?.range() {
                        saved.created_since = saved.created_since ?? range.start
                        saved.created_before = saved.created_before ?? range.end
                    }
                    var filter = try await model.quickSearchFilters(saved, vault: request.vault)
                    filter["quick_search_group"] = chip.destination?.filterGroup
                    filters.append(filter)
                } else if let destination = chip.destination {
                    filters.append(["space": destination.id])
                } else {
                    filters.append(["query": chip.title, "quick_search_space_names": true])
                }
            }
            args["chips"] = try await model.rankQuickSearchImages(filters, query: request.query, vault: request.vault)
            args["selected_suggestions"] = request.chips.compactMap { $0.destination?.id }
            let data = try await VaultRPC.call("quick_search", args, vault: request.vault)
            let results = try JSONDecoder().decode(Response.self, from: data)
            try Task.checkCancellation()
            guard request == self.request else { return }
            hits = results.captures
            destinations = results.destinations
            loaded = request
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled, request == self.request else { return }
            failure = error.localizedDescription
        }
    }
}

private struct QuickSearchHeaderLayout: Layout {
    let spacing: CGFloat
    private let rowHeight: CGFloat = 48
    private let rowStep: CGFloat = 40

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 736
        let frames = frames(width: width, subviews: subviews)
        let height = frames.dropLast().last.map { $0.midY + rowHeight / 2 } ?? rowHeight
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        guard let close = subviews.last, subviews.count >= 2 else { return [] }
        let closeSize = close.sizeThatFits(.unspecified)
        let trailing = width - closeSize.width - spacing
        var x: CGFloat = 0
        var y: CGFloat = 0
        var frames: [CGRect] = []
        for view in subviews.dropLast(2) {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > trailing {
                x = 0
                y += rowStep
            }
            frames.append(CGRect(x: x, y: y + (rowHeight - size.height) / 2,
                                 width: size.width, height: size.height))
            x += size.width + spacing
        }
        if x > 0 && trailing - x < QuickSearchField.width {
            x = 0
            y += rowStep
        }
        frames.append(CGRect(x: x, y: y + (rowHeight - QuickSearchField.height) / 2,
                             width: max(0, min(QuickSearchField.width, trailing - x)), height: QuickSearchField.height))
        frames.append(CGRect(x: width - closeSize.width, y: (rowHeight + y - closeSize.height) / 2,
                             width: closeSize.width, height: closeSize.height))
        return frames
    }
}

private struct QuickSearchField: NSViewRepresentable {
    static let width: CGFloat = 260
    static let height: CGFloat = 36
    static let font = NSFont.systemFont(ofSize: 18, weight: .semibold)
    static let badgeWidth: CGFloat = 30
    static let cueSpacing: CGFloat = 5
    @Binding var query: String
    @Binding var composing: Bool
    let suggestion: String?
    let focusRevision: Int
    let move: (Int) -> Bool
    let submit: () -> Void
    let complete: () -> Bool
    let focusClose: () -> Void

    static func cueLayout(_ query: String, suggestion: String?,
                          width: CGFloat) -> (offset: CGFloat, label: String, labelWidth: CGFloat)? {
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let offset = (query as NSString).size(withAttributes: attributes).width + 5
        let badge = suggestion == nil ? 0 : badgeWidth + cueSpacing
        // The inline cue extends four points past the editable field.
        let available = min(Self.width, width) + 4 - offset - badge
        guard available >= (suggestion == nil ? 18 : 32) else { return nil }
        let label = "— \(suggestion ?? "Enter to add")"
        let labelWidth = ceil((label as NSString).size(withAttributes: attributes).width)
        return (offset, label, min(labelWidth, available))
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? Self.width, height: Self.height)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: query)
        let cell = CenteredCell(textCell: query)
        cell.isEditable = true
        cell.isSelectable = true
        field.cell = cell
        field.placeholderString = "Search captures…"
        field.setAccessibilityLabel("Search")
        field.isBordered = false
        field.focusRingType = .none
        field.drawsBackground = false
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.font = Self.font
        field.delegate = context.coordinator
        DispatchQueue.main.async { [weak field] in
            guard let field, let window = field.window else { return }
            window.initialFirstResponder = field
            window.makeFirstResponder(field)
        }
        return field
    }

    private final class CenteredCell: NSTextFieldCell {
        private func centered(_ rect: NSRect) -> NSRect {
            let height = min(rect.height, cellSize(forBounds: rect).height)
            return NSRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height)
        }

        override func drawingRect(forBounds rect: NSRect) -> NSRect {
            super.drawingRect(forBounds: centered(rect))
        }

        override func edit(withFrame rect: NSRect, in view: NSView, editor: NSText, delegate: Any?, event: NSEvent?) {
            super.edit(withFrame: centered(rect), in: view, editor: editor, delegate: delegate, event: event)
        }

        override func select(withFrame rect: NSRect, in view: NSView, editor: NSText, delegate: Any?,
                             start: Int, length: Int) {
            super.select(withFrame: centered(rect), in: view, editor: editor, delegate: delegate, start: start, length: length)
        }
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        let previousRevision = context.coordinator.view.focusRevision
        context.coordinator.view = self
        let help = suggestion.flatMap {
            Self.cueLayout(query, suggestion: $0, width: field.bounds.width) == nil ? nil : $0
        }
        field.setAccessibilityHelp(help.map { "Press Tab to complete \($0)" })
        guard (field.currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
        if field.stringValue != query { field.stringValue = query }
        if focusRevision != previousRevision {
            DispatchQueue.main.async { [weak field] in
                guard let field, let window = field.window else { return }
                window.makeFirstResponder(field)
                field.currentEditor()?.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var view: QuickSearchField
        init(_ view: QuickSearchField) { self.view = view }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let marked = (field.currentEditor() as? NSTextView)?.hasMarkedText() == true
            view.composing = marked
            if !marked { view.query = field.stringValue }
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            view.composing = false
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch command {
            case #selector(NSResponder.moveUp(_:)): return view.move(-3)
            case #selector(NSResponder.moveDown(_:)): return view.move(3)
            case #selector(NSResponder.moveLeft(_:)): return view.move(-1)
            case #selector(NSResponder.moveRight(_:)): return view.move(1)
            case #selector(NSResponder.insertTab(_:)):
                if view.suggestion == nil || QuickSearchField.cueLayout(view.query, suggestion: view.suggestion,
                                                                       width: control.bounds.width) == nil || !view.complete() {
                    view.focusClose()
                }
                return true
            case #selector(NSResponder.insertNewline(_:)): view.submit(); return true
            default: return false
            }
        }
    }
}

private struct QuickSearchTile: View {
    let capture: Capture
    let selected: Bool
    let select: () -> Void
    let open: () -> Void
    @AppStorage(LinkCoverSource.preference) private var preferredCover = LinkCoverSource.page
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false
    @State private var copied = false
    @State private var preview: CGImage?

    private var isLink: Bool { LinkCoverSource.supported(capture) }

    private var artworkPath: String? {
        if isLink {
            return LinkCoverSource.image(in: capture, preferred: preferredCover)
        }
        let poster = capture.attachments?.first { ["pdf_thumbnail", "video_thumbnail"].contains($0.kind) }
        return poster?.fileURL?.path ?? capture.file
    }

    private var excerpt: String {
        String(capture.body.prefix(240)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            Button(action: select) {
                VStack(spacing: 10) {
                    artwork
                        .frame(width: capture.kind == "video" ? 188 : 106, height: 106)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                    HStack(spacing: 4) {
                        Text(verbatim: capture.displayTitle).lineLimit(1)
                        if isLink {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10))
                                .accessibilityHidden(true)
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 192)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .frame(height: 182)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                if LibraryCardOpening.opens(on: 2, modifiers: NSApp.currentEvent?.modifierFlags ?? []) { open() }
            })
            .accessibilityLabel(capture.displayTitle)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityAction(named: Text("Open"), open)
            .accessibilityAction(named: Text("Copy"), copy)
            .contextMenu {
                Button("Open", action: open)
                Button("Copy", action: copy)
            }

            if hovering {
                VStack(spacing: 6) {
                    Button(action: copy) {
                        Text(copied ? "Copied" : "Copy")
                            .foregroundStyle(.primary)
                            .frame(width: 100, height: 28)
                            .background(Color(white: colorScheme == .dark ? 0.22 : 0.87), in: Capsule())
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .buttonStyle(.plain)
            }
        }
        .background {
            let tint = colorScheme == .dark ? Color.white : Color.black
            RoundedRectangle(cornerRadius: 8)
                .fill(tint.opacity(selected ? 0.13 : 0.055))
        }
        .onHover {
            hovering = $0
            if !$0 { copied = false }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { copied = false }
        }
        .task(id: artworkPath) {
            preview = nil
            guard let artworkPath else { return }
            let image = await LibraryImages.shared.thumbnail(for: artworkPath)
            if !Task.isCancelled { preview = image }
        }
    }

    @ViewBuilder private var artwork: some View {
        if let preview {
            Image(decorative: preview, scale: 1)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else if let swatch = capture.swatch {
            swatch.color
        } else if isLink {
            Image(systemName: "link")
                .font(.system(size: 23))
                .foregroundStyle(.secondary)
        } else if !excerpt.isEmpty {
            Text(verbatim: excerpt)
                .font(.system(size: 8, design: capture.kind == "quote" ? .serif : .default))
                .lineLimit(3)
                .lineSpacing(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .frame(width: 80)
                .background(colorScheme == .dark ? Color(white: 0.22) : Color(white: 0.91),
                            in: RoundedRectangle(cornerRadius: 6))
                .frame(width: 92, height: 68)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
        } else {
            Image(systemName: LibraryCaptureTypes.icon(for: capture.kind))
                .font(.title)
                .foregroundStyle(.secondary)
        }
    }

    private func copy() {
        let clipboard = NSPasteboard.general
        let fileURL: URL
        if let file = capture.file {
            fileURL = URL(fileURLWithPath: file)
        } else if capture.kind == "note" || capture.kind == "quote" {
            let body = Data(capture.body.utf8)
            let digest = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("ScrollablePasteboard", isDirectory: true)
                .appendingPathComponent(digest, isDirectory: true)
            fileURL = directory.appendingPathComponent("note.md")
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])
                // A consumer may still need an earlier URL after the next copy.
                try body.write(to: fileURL, options: .atomic)
            } catch {
                NSSound.beep()
                return
            }
        } else {
            clipboard.clearContents()
            copied = clipboard.setString(capture.url ?? (capture.body.isEmpty ? capture.displayTitle : capture.body),
                                         forType: .string)
            return
        }
        guard FileManager.default.isReadableFile(atPath: fileURL.path) else {
            copied = false
            NSSound.beep()
            return
        }
        clipboard.clearContents()
        copied = clipboard.writeObjects([fileURL as NSURL])
    }
}
