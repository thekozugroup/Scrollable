import SwiftUI

// Keep the user's filters and picks when the reader replaces the canvas.
final class GraphSession: ObservableObject {
    enum Mode: String, CaseIterable { case styles = "Styles", captures = "Captures" }
    @Published var mode = Mode.styles {
        didSet { if mode != oldValue { comparison = nil } }
    }
    @Published var filter = GraphFilter() {
        didSet {
            if oldValue != filter { resetFocus(); review = false }
        }
    }
    @Published var space: String? {
        didSet { if space != oldValue { resetScope() } }
    }
    @Published var selected: String? {
        didSet { comparison = nil }
    }
    @Published var picks = [String]() {
        didSet { if picks != oldValue { comparison = nil } }
    }
    var comparison: Task<Void, Never>? {
        didSet { oldValue?.cancel() }
    }
    @Published var camera = GraphCamera()
    @Published var review = false
    var readerOrder = [String]()
    var trail = [String]()
    var cached: [GraphEntry] = []

    func pick(_ id: String) {
        if let index = picks.firstIndex(of: id) { picks.remove(at: index) }
        else { picks.append(id) }
        if picks.isEmpty { review = false }
    }

    func toggle(_ trait: String) {
        if let index = filter.traits.firstIndex(of: trait) { filter.traits.remove(at: index) }
        else { filter.traits.append(trait) }
    }

    func focus(_ item: GraphEntry) {
        if review && filter.apply(to: [item]).isEmpty { filter = GraphFilter() }
        if let selected, selected != item.id {
            if let index = trail.firstIndex(of: item.id) { trail.removeSubrange(index...) }
            else { trail.append(selected) }
        }
        selected = item.id
        mode = .captures
        review = false
        camera = GraphCamera()
    }

    func back() {
        selected = trail.popLast()
        camera = GraphCamera()
    }

    func resetFocus() {
        selected = nil
        trail = []
        camera = GraphCamera()
    }

    private func resetScope() {
        cached = []
        readerOrder = []
        filter = GraphFilter()
        picks = []
        review = false
        resetFocus()
    }
}

struct CaptureGraph: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject var session: GraphSession
    let leadingClearance: CGFloat
    let openCapture: (String) -> Void
    let similar: ([GraphEntry]) -> Void

    private struct Source: Equatable {
        let vault: URL
        let space: String?
        let revision, retry: Int
    }

    private struct Request: Equatable {
        let generation: Int
        let mode: GraphSession.Mode
        let filter: GraphFilter
        let selected: String?
    }

    @State private var retry = 0
    @State private var catalog = [GraphEntry]()
    @State private var byID = [String: Int]()
    @State private var current: Source?
    @State private var generation = 0
    @State private var progress = 0
    @State private var reading = false
    @State private var overview = GraphOverview()
    @State private var neighbors = GraphNeighbors()
    @State private var last: Request?
    @State private var error: String?
    @State private var hover: String?
    @State private var preview: GraphEntry?
    @State private var boardKey = UUID()
    @State private var showTopics = false
    @State private var canvasSize = CGSize.zero
    @State private var layout = GraphLayout(size: .zero, count: 0, links: [], styles: true)

    private var source: Source {
        Source(vault: model.vault, space: session.space, revision: model.overviewRevision, retry: retry)
    }

    private var request: Request {
        Request(generation: generation, mode: session.mode, filter: session.filter, selected: session.selected)
    }

    private var styles: Bool { last?.mode == .styles && !overview.topics.isEmpty }
    private var staleResults: Bool {
        current?.vault != model.vault || current?.space != session.space ||
            last?.generation != generation || last?.filter != session.filter || last?.mode != session.mode
    }
    private var isLoading: Bool { reading || current != source || request != last }
    private var selected: GraphEntry? { session.selected.flatMap { entry($0) } }
    private func entry(_ id: String) -> GraphEntry? { byID[id].map { catalog[$0] } }

    var body: some View {
        VStack(spacing: 0) {
            header
            filters
            if let error {
                placeholder("Couldn’t load this graph", message: error, retry: true)
            } else if current == nil || last == nil || (reading && overview.entries.isEmpty) {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(progress > 0 ? "Reading \(progress.formatted()) captures…" : "Mapping connections…")
                        .foregroundStyle(.secondary).monospacedDigit()
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if overview.entries.isEmpty && !session.review {
                placeholder(catalog.isEmpty ? "No captures yet" : "No matching captures",
                            message: catalog.isEmpty ? "Save inspiration here to see connections." : "Try a different style or search.")
                if !session.picks.isEmpty { tray.disabled(staleResults).allowsHitTesting(!staleResults) }
            } else {
                board.disabled(staleResults).allowsHitTesting(!staleResults)
                Divider()
                tray.disabled(staleResults).allowsHitTesting(!staleResults)
            }
        }
        .onChange(of: model.spaceRows.map(\.selector)) { _, rows in
            if let space = session.space, !rows.contains(space) { session.space = nil }
        }
        .onDisappear { session.comparison = nil }
        .onChange(of: session.filter) { _, _ in hover = nil; preview = nil }
        .onChange(of: session.mode) { _, mode in
            if mode == .styles { resetFocus() }
            session.camera = GraphCamera()
        }
        .task(id: source) { await load(source) }
        .task(id: request) { await update(request) }
    }

    private func resetFocus() {
        session.resetFocus()
        hover = nil
        preview = nil
    }

    private var header: some View {
        HStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                Text("Similarity Graph").fixedSize()
                Text("Graph").fixedSize()
                Image(systemName: "point.3.connected.trianglepath.dotted")
            }.font(.headline).accessibilityAddTraits(.isHeader)
            if isLoading && last != nil && error == nil {
                ProgressView().controlSize(.small).accessibilityLabel("Updating graph")
            }
            Spacer(minLength: 0)
            Menu {
                Picker("Space", selection: $session.space) {
                    Text("Entire Library").tag(nil as String?)
                    ForEach(model.spaceRows, id: \.selector) { row in
                        Text(model.spaceMenuLabel(row)).tag(Optional(row.selector))
                    }
                }.pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: session.space == nil ? "tray" : "folder")
                    Text(session.space.map(model.spaceLabel) ?? "Entire Library").lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .font(.callout.weight(.medium)).padding(.horizontal, 12)
                .frame(minHeight: 32).contentShape(Capsule())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                .frame(minWidth: 94, maxWidth: 144, alignment: .trailing).layoutPriority(1)
                .accessibilityLabel("Filter graph by Space")
            Picker("View", selection: $session.mode) {
                ForEach(GraphSession.Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        .padding(.leading, leadingClearance).padding(.horizontal, 16).frame(height: LibraryTitleBar.height)
    }

    @ViewBuilder private var filters: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search graph", text: $session.filter.query)
                    .textFieldStyle(.plain).onExitCommand { session.filter.query = "" }
                if !session.filter.query.isEmpty {
                    Button { session.filter.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }
            .frame(minWidth: 113, maxWidth: 240)
            .modifier(LibraryToolbarCapsule(horizontalPadding: 11))
            Menu {
                Picker("Content", selection: $session.filter.kind) {
                    ForEach(GraphFilter.Kind.allCases, id: \.self) { kind in Text(kind.rawValue).tag(kind) }
                }.pickerStyle(.inline)
            } label: {
                Label(session.filter.kind == .all ? "All types" : session.filter.kind.rawValue,
                      systemImage: "line.3.horizontal.decrease")
                    .padding(.horizontal, 11).frame(height: 32).contentShape(Capsule())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().modifier(LibraryToolbarCapsule(horizontalPadding: 7))
            Button { showTopics.toggle() } label: {
                Label("Style", systemImage: "plus").padding(.horizontal, 10).frame(height: 32).contentShape(Capsule())
            }.buttonStyle(LibraryPressStyle()).modifier(LibraryToolbarCapsule())
                .disabled(staleResults || overview.topics.isEmpty).help("Filter by style or topic")
                .popover(isPresented: $showTopics, arrowEdge: .bottom) {
                    GraphTopicPicker(topics: overview.topics) { topic in
                        showTopics = false
                        session.toggle(topic.id)
                    }
                }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                tool("minus", "Zoom out") { session.camera.zoom(to: session.camera.scale / 1.2) }.disabled(session.camera.scale <= 0.90)
                tool("arrow.up.left.and.arrow.down.right", "Fit graph") { session.camera = GraphCamera() }
                tool("plus", "Zoom in") { session.camera.zoom(to: session.camera.scale * 1.2) }.disabled(session.camera.scale >= 2.6)
            }.modifier(LibraryToolbarCapsule(horizontalPadding: 3)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).frame(height: 44)
        if !session.filter.traits.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(session.filter.traits, id: \.self) { trait in
                        Button { session.toggle(trait) } label: {
                            HStack(spacing: 6) {
                                Text(trait.capitalized).lineLimit(1)
                                Image(systemName: "xmark").font(.caption2.bold())
                            }
                            .font(.callout.weight(.medium)).padding(.horizontal, 10).frame(height: 26)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }.buttonStyle(LibraryPressStyle()).accessibilityLabel("Remove \(trait)")
                    }
                    if session.filter.traits.count > 1 {
                        Button("Clear") { session.filter.traits = [] }.buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 16)
            }.frame(height: 34)
        }
    }

    private func tool(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                .frame(width: 32, height: 32).contentShape(Rectangle())
        }.buttonStyle(LibraryPressStyle()).help(label).accessibilityLabel(label)
    }

    private func placeholder(_ title: String, message: String, retry: Bool = false) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "point.3.connected.trianglepath.dotted").font(.title2).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if retry { Button("Try Again") { self.retry += 1 } }
            else if !catalog.isEmpty { Button("Clear Filters") { session.filter = GraphFilter() } }
        }
        .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var board: some View {
        GeometryReader { geo in
            let count = styles ? overview.topics.count : neighbors.entries.count
            if count == 0 {
                placeholder("No matching captures", message: "Your selection is still available below.")
            } else {
                GraphBoard(layout: layout, overview: overview, neighbors: neighbors, styles: styles,
                           selected: session.selected, kept: Set(session.picks), camera: $session.camera, hover: $hover) { index in
                    if styles { session.toggle(overview.topics[index].id) }
                    else { session.focus(neighbors.entries[index]) }
                } refine: { edge in
                    session.filter.traits += [overview.topics[edge.from].id, overview.topics[edge.to].id]
                } keep: { item in
                    session.pick(item.id)
                } open: { id in
                    session.readerOrder = neighbors.entries.map(\.id)
                    openCapture(id)
                }
                .id(boardKey)
                .onChange(of: geo.size, initial: true) { _, size in
                    canvasSize = size
                    layout = GraphLayout(size: size, count: count, links: styles ? overview.links : neighbors.links,
                                         styles: styles, pinned: last?.selected != nil)
                }
            }
        }
    }

    private var tray: some View {
        let picks = session.picks.compactMap(entry)
        let membership = Set(session.picks)
        let actions = picks.isEmpty ? [selected].compactMap { $0 } : picks
        let anchored = session.selected != nil && !styles && neighbors.entries.first?.id == session.selected
        let items = session.review ? picks : (anchored ? neighbors.entries : overview.entries)
        let hoverItem = preview ?? (!styles ? hover.flatMap(entry) : nil)
        let topic = styles ? overview.topics.first { $0.id == hover } : nil
        let count = overview.entries.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if anchored {
                    tool("arrow.left", session.trail.isEmpty ? "Show all matches" : "Previous reference") { session.back() }
                        .contextMenu { Button("Show All Matches") { resetFocus() } }
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let item = hoverItem ?? selected {
                        Text(item.title).font(.headline)
                        Text(summary(item, previewing: hoverItem != nil))
                            .foregroundStyle(.secondary).help(item.source.note ?? item.source.description ?? "")
                    } else if let topic {
                        Text(topic.id.capitalized).font(.headline)
                        Text(connection(topic)).foregroundStyle(.secondary)
                    } else {
                        Text(reading ? "Reading \(max(progress, count).formatted()) captures…" : (count == 1 ? "1 capture" : "\(count.formatted()) captures")).font(.headline)
                        if picks.isEmpty {
                            ViewThatFits(in: .horizontal) {
                                Text(styles ? "Click a style, or a number on a line to combine two" : "Choose a capture to see its closest connections").fixedSize()
                                Text(styles ? "Click to combine styles" : "Choose a capture").fixedSize()
                                EmptyView()
                            }.foregroundStyle(.secondary)
                        }
                    }
                }.lineLimit(1).truncationMode(.tail).font(.caption)
                Spacer(minLength: 0)
                if !picks.isEmpty {
                    HStack(spacing: 0) {
                        Button { session.review.toggle() } label: {
                            Text(session.review ? "Show matches" : "\(picks.count) selected").font(.callout.weight(.medium))
                                .lineLimit(1).fixedSize().padding(.leading, 11).frame(height: 32)
                        }.buttonStyle(.plain).help("Review your selection")
                        tool("xmark", "Clear selection") { session.review = false; session.picks = [] }
                    }.modifier(LibraryToolbarCapsule()).fixedSize()
                } else if let selected {
                    if anchored && items.count > 1 {
                        tool("checkmark.circle", "Select reference and all \(items.count - 1) connections") {
                            session.picks = items.map(\.id)
                        }
                        .modifier(LibraryToolbarCapsule()).disabled(isLoading)
                    }
                    tool("arrow.up.left.and.arrow.down.right.square", "Open \(selected.title)") {
                        session.readerOrder = items.map(\.id)
                        openCapture(selected.id)
                    }
                        .modifier(LibraryToolbarCapsule())
                } else {
                    Button {
                        session.picks = items.map(\.id)
                    } label: {
                        Label("Select All", systemImage: "checkmark.circle")
                            .padding(.horizontal, 11).frame(height: 32).contentShape(Capsule())
                    }.buttonStyle(LibraryPressStyle()).modifier(LibraryToolbarCapsule()).disabled(items.isEmpty || isLoading)
                        .help("Select all \(items.count) matching captures")
                }
                if !actions.isEmpty {
                    let comparable = (actions.count == 1 && !actions[0].image) ||
                        (actions.count <= 5_000 && actions.allSatisfy { $0.image && $0.visualIssue == nil })
                    Button { similar(actions) } label: {
                        ViewThatFits(in: .horizontal) {
                            Label("Similar", systemImage: "photo.on.rectangle.angled").fixedSize()
                            Image(systemName: "photo.on.rectangle.angled").accessibilityLabel("Similar")
                        }.padding(.horizontal, 10).frame(height: 32).contentShape(Capsule())
                    }
                    .buttonStyle(LibraryPressStyle()).modifier(LibraryToolbarCapsule()).disabled(!comparable)
                    .help(comparable ? "Find similar captures in the library" : "Choose one text capture or up to 5,000 available images")
                    ImageCurationMenu(target: .collection(actions.map(\.id)), model: model, menuTitle: "Add to Space")
                        .fixedSize().padding(.horizontal, 3)
                }
            }.frame(height: 36).padding(.horizontal, 16)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(items) { item in
                        GraphPreview(item: item, selected: item.id == session.selected, kept: membership.contains(item.id),
                                     focus: { session.focus(item) }, pick: { session.pick(item.id) },
                                     open: { session.readerOrder = items.map(\.id); openCapture(item.id) })
                        .onHover { inside in
                            if inside { preview = item }
                            else if preview?.id == item.id { preview = nil }
                        }
                    }
                }.padding(.horizontal, 16).padding(.vertical, 3)
            }
            .frame(height: 76)
            .id(session.review ? "review" : session.selected ?? "all")
            .onChange(of: session.review) { _, _ in preview = nil }
        }
        .padding(.top, 8).padding(.bottom, 10)
        .background(.primary.opacity(0.018))
    }

    private func summary(_ item: GraphEntry, previewing: Bool) -> String {
        if let issue = item.visualIssue { return issue }
        if let reason = neighbors.explanations[item.id] { return reason }
        if previewing, let note = item.source.note, !note.isEmpty { return note }
        if item.id == session.selected {
            let count = max(0, neighbors.entries.count - 1)
            let label = count == 0 ? "No close connections" : count == 1 ? "1 connection" : "\(count) connections"
            return neighbors.usedImageVectors ? label + " · EmbeddingGemma" : label
        }
        return item.traits.isEmpty ? item.source.kind.capitalized : item.traits.prefix(4).joined(separator: " · ").capitalized
    }

    private func connection(_ topic: GraphTopic) -> String {
        if let i = overview.topics.firstIndex(where: { $0.id == topic.id }),
           let link = overview.links.first(where: { $0.from == i || $0.to == i }) {
            let name = overview.topics[link.from == i ? link.to : link.from].id
            return "\(link.overlap) of \(topic.count) also match \(name)"
        }
        return topic.count == 1 ? "1 capture" : "\(topic.count) captures"
    }

    private func load(_ key: Source) async {
        let refresh = current?.vault == key.vault && current?.space == key.space
        if !refresh {
            catalog = []; byID = [:]; current = nil; last = nil; hover = nil; preview = nil
        }
        progress = 0
        reading = true
        error = nil
        do {
            if refresh { try await Task.sleep(for: .milliseconds(220)) }
            let previous = refresh ? catalog : session.cached
            let entries = try await GraphEntry.load(vault: key.vault, space: key.space, previous: previous, preview: { first in
                await MainActor.run {
                    guard !Task.isCancelled, source == key, session.selected == nil, session.picks.isEmpty else { return }
                    publish(first, key: key)
                }
            }, progress: { amount in
                await MainActor.run { if source == key { progress = amount } }
            })
            try Task.checkCancellation()
            guard key == source else { return }
            reading = false
            if refresh && last == request && entries.elementsEqual(catalog, by: {
                $0.source == $1.source && $0.version == $1.version && ($0.appearance == nil) == ($1.appearance == nil)
            }) {
                current = key
                return
            }
            session.cached = entries
            publish(entries, key: key)
            if let id = session.selected, byID[id] == nil { resetFocus() }
            session.trail.removeAll { byID[$0] == nil }
            if !session.picks.isEmpty { session.picks.removeAll { byID[$0] == nil } }
            if session.picks.isEmpty { session.review = false }
        } catch {
            guard !Task.isCancelled, source == key else { return }
            self.error = error.localizedDescription
        }
    }

    private func publish(_ entries: [GraphEntry], key: Source) {
        catalog = entries
        byID = Dictionary(entries.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        current = key
        generation += 1
    }

    private func update(_ key: Request) async {
        guard current == source else { return }
        let entries = catalog, vault = model.vault
        let existing = last?.generation == key.generation && last?.filter == key.filter ? overview : nil
        do {
            if last?.filter.query != key.filter.query && last != nil { try await Task.sleep(for: .milliseconds(130)) }
            let task = Task.detached(priority: .userInitiated) {
                let overview = existing ?? GraphOverview(entries: key.filter.apply(to: entries), excluding: key.filter.traits)
                let filtered = overview.entries
                try Task.checkCancellation()
                let pinImage = key.selected.flatMap { id in filtered.first { $0.id == id } }?.appearance != nil
                let local = pinImage ? await SimilarityModel.shared.cachedModel() : nil
                try Task.checkCancellation()
                let map = key.mode == .captures || overview.topics.isEmpty
                    ? try await GraphNeighbors.make(filtered, anchor: key.selected, vault: vault, model: local) : GraphNeighbors()
                return (overview, map)
            }
            let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            try Task.checkCancellation()
            guard key == request, current == source else { return }
            hover = nil
            preview = nil
            boardKey = UUID()
            overview = result.0
            neighbors = result.1
            last = key
            let topics = key.mode == .styles && !result.0.topics.isEmpty
            layout = GraphLayout(size: canvasSize, count: topics ? result.0.topics.count : result.1.entries.count,
                                 links: topics ? result.0.links : result.1.links, styles: topics, pinned: key.selected != nil)
        } catch {
            if !Task.isCancelled && key == request { self.error = error.localizedDescription }
        }
    }
}

private struct GraphPreview: View {
    let item: GraphEntry
    let selected, kept: Bool
    let focus, pick, open: () -> Void
    @State private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button {
            if (NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags).contains(.command) { pick() }
            else if NSApp.currentEvent?.type == .leftMouseUp && NSApp.currentEvent?.clickCount == 2 { open() }
            else { focus() }
        } label: {
            GraphArtwork(item: item)
                .frame(width: 70, height: 70)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.10)) }
                .overlay { if selected || kept { shape.inset(by: -2).stroke(Color.accentColor, lineWidth: 2) } }
                .contentShape(shape)
        }.buttonStyle(LibraryPressStyle())
        .accessibilityLabel(item.title)
        .overlay(alignment: .topTrailing) {
            Button(action: pick) {
                Image(systemName: kept ? "checkmark.circle.fill" : "plus.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(kept ? Color.white : Color.primary, kept ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
                    .font(.system(size: 17, weight: .medium)).shadow(radius: 2)
                    .frame(width: 27, height: 27).contentShape(Circle())
            }.buttonStyle(.plain)
                .opacity(hover || kept ? 1 : 0)
                .accessibilityLabel(kept ? "Remove \(item.title) from selection" : "Add \(item.title) to selection")
        }
        .onHover { hover = $0 }
        .help(item.help)
        .contextMenu {
            Button("Open Capture", action: open)
            Button(kept ? "Remove from Selection" : "Add to Selection", action: pick)
        }
    }
}

private struct GraphTopicPicker: View {
    let topics: [GraphTopic]
    let choose: (GraphTopic) -> Void
    @State private var search = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find a style or topic", text: $search).textFieldStyle(.plain)
            }.padding(12)
            Divider()
            ScrollView {
                LazyVStack(spacing: 2) {
                    let matches = search.isEmpty ? topics : topics.filter { $0.id.localizedStandardContains(search) }
                    if matches.isEmpty { Text("No matching styles").foregroundStyle(.secondary).padding() }
                    ForEach(matches) { item in
                        Button { choose(item) } label: {
                            HStack {
                                Text(item.id.capitalized).lineLimit(1)
                                Spacer()
                                Text(item.count, format: .number).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .padding(.horizontal, 7).frame(height: 28).contentShape(Rectangle())
                        }.buttonStyle(LibraryPressStyle())
                    }
                }.padding(6)
            }
        }.frame(width: 254, height: CGFloat(min(10, topics.count)) * 30 + 55)
    }
}
