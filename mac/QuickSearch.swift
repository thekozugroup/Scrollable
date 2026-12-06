import AppKit
import SwiftUI

@MainActor
final class QuickSearchController {
    private var panel: NSPanel?

    func show(model: LibraryModel, query: String = "", open: @escaping (String) -> Void,
              openLibrary: @escaping () -> Void) {
        if let panel, panel.isVisible, query.isEmpty {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        panel?.close()
        let panel = QuickSearchPanel(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 840),
                                     styleMask: .borderless, backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.title = "Quick Search"
        panel.contentView = NSHostingView(rootView: QuickSearchView(
            model: model, query: query, close: { [weak panel] in panel?.close() },
            open: { [weak panel] id in panel?.close(); open(id) },
            openLibrary: { [weak panel] in panel?.close(); openLibrary() }
        ))
        self.panel = panel
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}

private final class QuickSearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func close() {
        super.close()
        contentView = nil
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty {
            close()
        } else {
            super.sendEvent(event)
        }
    }
}

private struct QuickSearchView: View {
    @ObservedObject var model: LibraryModel
    @State var query: String
    let close: () -> Void
    let open: (String) -> Void
    let openLibrary: () -> Void
    @State private var hits: [Capture] = []
    @State private var destinations: [Destination] = []
    @State private var collection: Destination?
    @State private var previousQuery = ""
    @State private var loaded: Request?
    @State private var selected: String?
    @State private var failure: String?

    private struct Request: Equatable {
        let vault: URL
        let query: String
        let collection: Destination?
    }

    private struct Destination: Identifiable, Equatable, Decodable {
        let id: String
        let kind: String
        let name: String
        let color: String?
        let icon: String?
        let filters: SmartSpace.Filters?
    }

    private struct Response: Decodable {
        let captures: [Capture]
        let destinations: [Destination]
    }

    private var request: Request {
        Request(vault: model.vault, query: query.trimmingCharacters(in: .whitespacesAndNewlines), collection: collection)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.40)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                if let collection {
                    HStack {
                        Image(systemName: collection.kind == "smart" ? "line.3.horizontal.decrease.circle" : "folder")
                            .accessibilityHidden(true)
                        Text(collection.name).fontWeight(.medium)
                        Button("Clear Space", systemImage: "xmark", action: leaveCollection).labelStyle(.iconOnly)
                        Spacer()
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .frame(height: 30)
                }
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    QuickSearchField(query: $query, move: moveSelection, submit: {
                        if selected == nil, let destination = destinations.first, loaded == request {
                            enterCollection(destination)
                        } else if let hit = currentHit {
                            open(hit.id)
                        }
                    })
                    .frame(height: 30)
                    Button("Close", systemImage: "xmark.circle.fill", action: close)
                        .labelStyle(.iconOnly).buttonStyle(.plain)
                }
                .font(.system(size: 20))
                .padding(.horizontal, 16)
                .frame(height: 52)
                Divider()
                if loaded == request && !destinations.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(destinations) { destination in
                                Button {
                                    enterCollection(destination)
                                } label: {
                                    Label(destination.name, systemImage: destination.icon ??
                                          (destination.kind == "smart" ? "line.3.horizontal.decrease.circle" : "folder"))
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .tint(destination.color.flatMap { CaptureSwatch(hex: $0)?.color })
                            }
                        }.padding(.horizontal, 12).padding(.vertical, 6)
                    }
                    .scrollIndicators(.hidden)
                }
                if let failure {
                    ContentUnavailableView("Could not search", systemImage: "exclamationmark.circle", description: Text(failure))
                } else if loaded == request && hits.isEmpty {
                    ContentUnavailableView(request.query.isEmpty ? "No captures yet" : "No matches", systemImage: "magnifyingglass",
                                           description: Text(request.query.isEmpty ? "Recent captures will appear here." : "Try another title, tag, space, or URL."))
                } else if loaded == request {
                    ScrollViewReader { scroll in
                        ScrollView {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                ForEach(hits) { hit in
                                    QuickSearchTile(capture: hit, selected: hit.id == selected, open: { open(hit.id) })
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
                Button("Open Scrollable", systemImage: "square.stack.3d.up", action: openLibrary)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .padding(8)
                    .background(.regularMaterial, in: Circle())
                    .padding(8)
            }
            .frame(width: 760, height: 540)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.primary.opacity(0.18)).allowsHitTesting(false) }
            .offset(y: -30)
        }
        .frame(width: 1120, height: 840)
        .task(id: request) { await search(request) }
        .onChange(of: model.vault) { _, _ in
            collection = nil
            previousQuery = ""
        }
    }

    private func enterCollection(_ destination: Destination) {
        previousQuery = query
        collection = destination
        query = ""
    }

    private func leaveCollection() {
        collection = nil
        query = previousQuery
    }

    private var currentHit: Capture? {
        guard loaded == request else { return nil }
        return hits.first(where: { $0.id == selected }) ?? hits.first
    }

    private func moveSelection(_ delta: Int) {
        guard loaded == request, !hits.isEmpty else { return }
        let current = selected.flatMap { id in hits.firstIndex { $0.id == id } }
        let next = current.map { min(max(0, $0 + delta), hits.count - 1) } ?? 0
        selected = hits[next].id
    }

    private func search(_ request: Request) async {
        failure = nil
        selected = nil
        do {
            if !request.query.isEmpty { try await Task.sleep(for: .milliseconds(140)) }
            var args: [String: Any] = ["query": request.query]
            if let collection = request.collection {
                if let saved = collection.filters {
                    args["filters"] = try await model.quickSearchFilters(saved, vault: request.vault)
                } else {
                    args["space"] = collection.id
                }
            }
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

private struct QuickSearchField: NSViewRepresentable {
    @Binding var query: String
    let move: (Int) -> Void
    let submit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: query)
        field.placeholderString = "Search captures…"
        field.setAccessibilityLabel("Search")
        field.isBordered = false
        field.focusRingType = .none
        field.drawsBackground = false
        field.font = .systemFont(ofSize: 20)
        field.delegate = context.coordinator
        DispatchQueue.main.async { [weak field] in
            guard let field, let window = field.window else { return }
            window.initialFirstResponder = field
            window.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.view = self
        if field.stringValue != query { field.stringValue = query }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var view: QuickSearchField
        init(_ view: QuickSearchField) { self.view = view }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { view.query = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.moveUp(_:)): view.move(-3)
            case #selector(NSResponder.moveDown(_:)): view.move(3)
            case #selector(NSResponder.insertNewline(_:)): view.submit()
            default: return false
            }
            return true
        }
    }
}

private struct QuickSearchTile: View {
    let capture: Capture
    let selected: Bool
    let open: () -> Void
    @State private var hovering = false
    @State private var preview: CGImage?

    var body: some View {
        ZStack {
            Button(action: open) {
                VStack(spacing: 10) {
                    Group {
                        if let preview {
                            Image(decorative: preview, scale: 1).resizable().scaledToFit()
                        } else if let swatch = capture.swatch {
                            swatch.color
                        } else if !capture.body.isEmpty {
                            Text(capture.body).font(.caption).lineLimit(3)
                                .padding(8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                        } else {
                            Image(systemName: LibraryCaptureTypes.icon(for: capture.kind)).font(.title)
                        }
                    }
                    .frame(width: 106, height: 106)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    Text(capture.displayTitle).lineLimit(1).font(.subheadline)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 182)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(capture.displayTitle)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if hovering || selected {
                VStack(spacing: 5) {
                    Button("Open", action: open).buttonStyle(.borderedProminent)
                    Button("Copy", action: copy).buttonStyle(.bordered)
                }.buttonBorderShape(.capsule)
            }
        }
        .background(.primary.opacity(selected ? 0.11 : 0.05), in: RoundedRectangle(cornerRadius: 10))
        .onHover { hovering = $0 }
        .task(id: capture.file) {
            preview = nil
            if let file = capture.file { preview = await LibraryImages.shared.thumbnail(for: file) }
        }
    }

    private func copy() {
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        if let file = capture.file {
            clipboard.writeObjects([URL(fileURLWithPath: file) as NSURL])
        } else {
            clipboard.setString(capture.url ?? (capture.body.isEmpty ? capture.displayTitle : capture.body), forType: .string)
        }
    }
}
