import Darwin
import NaturalLanguage
import SwiftUI

struct CaptureGraph: View {
    @ObservedObject var model: LibraryModel
    let openCapture: (String) -> Void
    private static let nodeLimit = 240

    @State private var kind = GraphKind.all
    @State private var space: String? = nil
    @State private var loadedKind: GraphKind?
    @State private var loadedSpace: String?
    @State private var graph = GraphResult()
    @State private var retry = 0
    @State private var loading = false
    @State private var error: String?
    @State private var selected: String?
    @State private var hovered: String?
    @State private var offset = CGSize.zero
    @State private var dragOrigin = CGSize.zero
    @State private var zoom: CGFloat = 1
    @State private var zoomOrigin: CGFloat = 1
    @State private var nodeOffsets: [String: CGSize] = [:]
    @State private var velocities: [String: CGSize] = [:]
    @State private var motion = 0
    @State private var draggingNode: String?
    @State private var nodeOrigin = CGSize.zero
    @State private var dragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let themeColors: [Color] = [.blue, .purple, .teal, .orange, .pink, .indigo, .green, .brown]

    private enum GraphKind: String, CaseIterable {
        case all = "All", images = "Images", text = "Text"
    }

    private struct Request: Equatable {
        let vault: URL
        let kind: GraphKind
        let space: String?
        let revision: Int
        let retry: Int
    }

    private var focus: String? { draggingNode ?? selected ?? hovered }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Space", selection: $space) {
                    Text("Entire Library").tag(nil as String?)
                    ForEach(model.spaceRows, id: \.selector) { row in
                        Text(model.spaceMenuLabel(row)).tag(Optional(row.selector))
                    }
                }.labelsHidden().frame(maxWidth: 220, alignment: .leading).accessibilityLabel("Filter graph by space")
                Spacer(minLength: 0)
                Picker("Capture type", selection: $kind) {
                    ForEach(GraphKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            .padding(.horizontal, 16).frame(height: 46)
            Divider()
            if graph.nodes.isEmpty {
                VStack(spacing: 10) {
                    if loading { ProgressView("Mapping connections…") }
                    else {
                        Image(systemName: "point.3.connected.trianglepath.dotted").font(.title)
                        Text(error ?? "No captures match these filters.").multilineTextAlignment(.center)
                        if error != nil { Button("Try Again") { retry += 1 } }
                    }
                }
                .foregroundStyle(.secondary).padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 12) {
                    Text(graph.sampled ? "Latest \(graph.nodes.count)" : "\(graph.nodes.count) captures")
                        .monospacedDigit().fixedSize()
                    ViewThatFits(in: .horizontal) {
                        legend(6)
                        legend(4)
                        legend(3)
                        legend(2)
                        legend(1)
                        Color.clear.frame(width: 0)
                    }
                    Spacer(minLength: 0)
                    if loading { ProgressView().controlSize(.small) }
                    HStack(spacing: 0) {
                        tool("minus", "Zoom out") { setZoom(zoom / 1.25) }.disabled(zoom <= 0.4)
                        tool("arrow.up.left.and.arrow.down.right", "Reset View") { resetView() }
                        tool("plus", "Zoom in") { setZoom(zoom * 1.25) }.disabled(zoom >= 6)
                    }
                    .modifier(LibraryToolbarCapsule(horizontalPadding: 3))
                }
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).frame(height: 38)
                graphCanvas
                Divider()
                inspector
            }
        }
        .onChange(of: model.spaceRows.map(\.selector)) { _, spaces in
            if let space, !spaces.contains(space) { self.space = nil }
        }
        .task(id: Request(vault: model.vault, kind: kind, space: space, revision: model.overviewRevision, retry: retry)) {
            await load()
        }
        .task(id: motion) {
            guard !reduceMotion, draggingNode != nil || !nodeOffsets.isEmpty else { return }
            var releasedFrames = 0
            while !Task.isCancelled, releasedFrames < 100 {
                if draggingNode == nil { releasedFrames += 1 }
                if !stepMotion() && draggingNode == nil { break }
                do { try await Task.sleep(for: .milliseconds(16)) }
                catch { return }
            }
            if !Task.isCancelled && draggingNode == nil {
                nodeOffsets.removeAll()
                velocities.removeAll()
            }
        }
    }

    private func legend(_ count: Int) -> some View {
        HStack(spacing: 14) {
            ForEach(Array(graph.themes.prefix(count)), id: \.self) { theme in
                HStack(spacing: 5) {
                    Circle().fill(color(for: theme)).frame(width: 8, height: 8)
                    Text(theme.capitalized).lineLimit(1)
                }
            }
        }.fixedSize()
    }

    private func tool(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.body).frame(width: 30, height: 30).contentShape(Rectangle())
        }.buttonStyle(LibraryPressStyle()).help(title).accessibilityLabel(title)
    }

    private var inspector: some View {
        HStack(spacing: 12) {
            Menu {
                Picker("Selected capture", selection: $selected) {
                    Text("Clear selection").tag(nil as String?)
                    ForEach(graph.nodes, id: \.capture.id) { node in
                        Text(node.capture.displayTitle).tag(Optional(node.capture.id))
                    }
                }.pickerStyle(.inline)
            } label: {
                Image(systemName: "list.bullet").frame(width: 30, height: 30)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .modifier(LibraryToolbarCapsule())
                .accessibilityLabel("Select a capture").help("Select a capture")
            if let node = graph.nodes.first(where: { $0.capture.id == focus }) {
                if node.capture.kind == "image", let path = node.capture.file {
                    CaptureThumbnail(path: path, version: nil).id(path)
                        .frame(width: 50, height: 50).clipShape(RoundedRectangle(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(node.capture.displayTitle).font(.headline)
                    if !node.labels.isEmpty {
                        Text(node.labels.prefix(4).joined(separator: " · ")).foregroundStyle(.secondary)
                    }
                    if let note = node.capture.user_note, !note.isEmpty {
                        Text(note).foregroundStyle(.secondary).help(note)
                    }
                }.lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                if let selected, selected == node.capture.id {
                    Button("Open") { openCapture(selected) }.controlSize(.large)
                    tool("xmark", "Clear selection") { self.selected = nil }
                }
            } else {
                Text("Hover to preview · Click to pin · Drag to explore")
                    .lineLimit(2).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }.padding(.horizontal, 16).frame(height: 80)
    }

    private func setZoom(_ value: CGFloat, pinching: Bool = false) {
        let next = min(6, max(0.4, value))
        offset = CGSize(width: offset.width * next / zoom, height: offset.height * next / zoom)
        zoom = next
        if !pinching { zoomOrigin = next }
        hovered = nil
    }

    private var graphCanvas: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                let points = graph.nodes.map { point($0, size: size) }
                let active = graph.nodes.firstIndex { $0.capture.id == focus }
                var neighbors = Set<Int>()
                for (a, b) in graph.edges {
                    let linked = a == active || b == active
                    if linked { neighbors.insert(a); neighbors.insert(b) }
                    var path = Path()
                    path.move(to: points[a]); path.addLine(to: points[b])
                    let ink = linked ? Color.accentColor.opacity(0.68) : .secondary.opacity(active == nil ? 0.20 : 0.07)
                    context.stroke(path, with: .color(ink), lineWidth: linked ? 1.6 : 0.8)
                }
                let radius = max(2.2, min(8, 8 * sqrt(fit(size).height * fit(size).width) * zoom))
                func draw(_ i: Int) {
                    let p = points[i]
                    let r = i == active ? max(5, radius + 2) : radius
                    let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
                    let ink = color(for: graph.nodes[i].theme)
                    let dim = active != nil && active != i && !neighbors.contains(i)
                    context.fill(Path(ellipseIn: rect), with: .color(ink.opacity(dim ? 0.24 : 1)))
                    if i == active || graph.nodes[i].capture.id == hovered {
                        context.stroke(Path(ellipseIn: rect.insetBy(dx: -3, dy: -3)), with: .color(ink), lineWidth: 1.5)
                    }
                }
                for i in points.indices where i != active { draw(i) }
                if let active { draw(active) }
            }
            .overlay {
                if !reduceMotion, let selected, let node = graph.nodes.first(where: { $0.capture.id == selected }) {
                    Circle().stroke(color(for: node.theme), lineWidth: 1.5)
                        .frame(width: 24, height: 24)
                        .modifier(GraphPulse()).id(selected)
                        .position(point(node, size: geometry.size))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard hypot(value.translation.width, value.translation.height) >= 4 || dragging else { return }
                if !dragging {
                    dragging = true
                    hovered = nil
                    draggingNode = hit(value.startLocation, size: geometry.size)?.capture.id
                    nodeOrigin = draggingNode.flatMap { nodeOffsets[$0] } ?? .zero
                    dragOrigin = offset
                    if draggingNode != nil && !reduceMotion { motion += 1 }
                }
                if let id = draggingNode {
                    nodeOffsets[id] = CGSize(width: nodeOrigin.width + value.translation.width / zoom,
                                             height: nodeOrigin.height + value.translation.height / zoom)
                } else {
                    offset = CGSize(width: dragOrigin.width + value.translation.width, height: dragOrigin.height + value.translation.height)
                }
            }.onEnded { value in
                if !dragging {
                    selected = hit(value.startLocation, size: geometry.size)?.capture.id
                }
                draggingNode = nil
                dragging = false
                hovered = nil
            })
            .simultaneousGesture(MagnificationGesture().onChanged { value in
                setZoom(zoomOrigin * value, pinching: true)
            }.onEnded { _ in zoomOrigin = zoom })
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    if !dragging { hovered = hit(location, size: geometry.size)?.capture.id }
                case .ended: hovered = nil
                }
            }
        }.clipped()
    }

    private func color(for theme: String?) -> Color {
        guard let theme, let index = graph.themes.firstIndex(of: theme) else { return .secondary }
        return Self.themeColors[index % Self.themeColors.count]
    }

    private func resetView() {
        hovered = nil
        offset = .zero; zoom = 1; zoomOrigin = 1
        draggingNode = nil; dragging = false
        nodeOffsets.removeAll(); velocities.removeAll()
        motion += 1
    }

    private func stepMotion() -> Bool {
        let ids = graph.nodes.map(\.capture.id)
        let displacements = ids.map { nodeOffsets[$0] ?? .zero }
        var forces = displacements.map { CGSize(width: -0.037 * $0.width, height: -0.037 * $0.height) }
        // Limit the total spring force on hubs with many incoming links.
        var degrees = Array(repeating: 0, count: ids.count)
        for (a, b) in graph.edges { degrees[a] += 1; degrees[b] += 1 }
        for (a, b) in graph.edges {
            let dx = (displacements[b].width - displacements[a].width) * 0.14
            let dy = (displacements[b].height - displacements[a].height) * 0.14
            let left = min(1, 6 / CGFloat(degrees[a]))
            let right = min(1, 6 / CGFloat(degrees[b]))
            forces[a].width += dx * left; forces[a].height += dy * left
            forces[b].width -= dx * right; forces[b].height -= dy * right
        }
        var moving = false
        var speeds = velocities, offsets = nodeOffsets
        for (index, id) in ids.enumerated() where id != draggingNode {
            let force = forces[index]
            let old = velocities[id] ?? .zero
            let next = CGSize(width: (old.width + force.width) * 0.68, height: (old.height + force.height) * 0.68)
            let delta = CGSize(width: displacements[index].width + next.width, height: displacements[index].height + next.height)
            if hypot(delta.width, delta.height) + hypot(next.width, next.height) > 0.06 { moving = true }
            speeds[id] = next
            offsets[id] = delta
        }
        velocities = speeds
        nodeOffsets = offsets
        return moving
    }

    private func fit(_ size: CGSize) -> CGSize {
        let x = min(2, max(1, size.width - 44) / graph.extent.width)
        let y = min(2, max(1, size.height - 44) / graph.extent.height)
        return CGSize(width: x, height: y)
    }

    private func point(_ node: GraphNode, size: CGSize) -> CGPoint {
        let delta = nodeOffsets[node.capture.id] ?? .zero
        let fit = fit(size)
        return CGPoint(x: size.width / 2 + (node.position.x * fit.width + delta.width) * zoom + offset.width,
                       y: size.height / 2 + (node.position.y * fit.height + delta.height) * zoom + offset.height)
    }

    private func hit(_ location: CGPoint, size: CGSize) -> GraphNode? {
        var closest: GraphNode?
        var distance: CGFloat = 14
        for node in graph.nodes {
            let p = point(node, size: size)
            let d = hypot(p.x - location.x, p.y - location.y)
            if d < distance { closest = node; distance = d }
        }
        return closest
    }

    private func load() async {
        loading = true; error = nil
        if loadedKind != kind || loadedSpace != space {
            graph = GraphResult()
            selected = nil
            resetView()
        }
        loadedKind = kind
        loadedSpace = space
        let vault = model.vault
        let selectedKind = kind
        let pageSize = Self.nodeLimit + 1
        var args: [String: Any] = ["scope": "all", "limit": pageSize, "sort": "newest"]
        if let space { args["space"] = space }
        if kind == .images { args["kind"] = "image" }
        do {
            var eligible: [Capture] = []
            var offset = 0
            while eligible.count <= Self.nodeLimit {
                args["offset"] = offset
                let data = try await VaultRPC.call("list", args, vault: vault)
                try Task.checkCancellation()
                let captures = try JSONDecoder().decode([Capture].self, from: data)
                eligible.append(contentsOf: selectedKind == .text ? captures.filter { $0.kind != "image" } : captures)
                guard captures.count == pageSize else { break }
                offset += captures.count
            }
            let sampled = eligible.count > Self.nodeLimit
            let sample = Array(eligible.prefix(Self.nodeLimit))
            let task = Task.detached(priority: .utility) {
                GraphResult.make(captures: sample, vault: vault, images: selectedKind != .text, sampled: sampled)
            }
            let result = await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            try Task.checkCancellation()
            hovered = nil
            if let selected, !result.nodes.contains(where: { $0.capture.id == selected }) { self.selected = nil }
            graph = result; loading = false
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            graph = GraphResult()
            self.error = "Could not load graph: \(error.localizedDescription)"; loading = false
        }
    }
}

private struct GraphPulse: ViewModifier {
    @State private var expanded = false

    func body(content: Content) -> some View {
        content.scaleEffect(expanded ? 1.8 : 0.8)
            .opacity(expanded ? 0 : 0.8)
            .onAppear {
                withAnimation(.easeOut(duration: 0.28)) { expanded = true }
            }
    }
}

private struct GraphNode {
    let capture: Capture
    var position: CGPoint
    let labels: [String]
    let theme: String?
}

private struct GraphResult {
    var nodes: [GraphNode] = []
    var edges: [(Int, Int)] = []
    var sampled = false
    var extent = CGSize(width: 1, height: 1)
    var themes: [String] = []

    static func make(captures: [Capture], vault: URL, images: Bool, sampled: Bool) -> Self {
        let directory = vault.resolvingSymlinksInPath().standardizedFileURL.appendingPathComponent("files", isDirectory: true)
        let fd = images ? open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW) : -1
        defer { if fd >= 0 { close(fd) } }
        let styleCache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(ImageSimilarityMode.composition.cacheSuffix)")
        let embedding = NLEmbedding.sentenceEmbedding(for: .english)
        let vectorCache = embedding.map { SearchFeatureCache(vault: vault, namespace: "graph-theme-en-r\($0.revision)") }
        var included: [Capture] = []
        var styles: [ImageAppearance?] = []
        var vectors: [[Float]?] = []
        var labelsByCapture: [[String]] = []
        for capture in captures where !capture.trashed {
            if Task.isCancelled { return Self() }
            var labels = capture.tags
            var style: ImageAppearance?
            if capture.kind == "image", fd >= 0, let path = capture.file {
                let file = URL(fileURLWithPath: path)
                if file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == directory.path {
                    style = try? ImageComparisonFeature.managed(id: capture.id, name: file.lastPathComponent,
                        directory: fd, cache: styleCache, mode: .composition).appearance
                    labels = (style?.labels ?? []) + labels
                }
            }
            var seen = Set<String>()
            labels = labels.map { $0.lowercased() }.filter { !$0.isEmpty && seen.insert($0).inserted }
            let text: String
            if style != nil {
                // Exclude filenames, rejected attributes and preference votes from theme clustering.
                let image = StyleImage(id: capture.id, name: "", tags: capture.tags, note: capture.user_note,
                                       description: capture.description, preference: nil)
                text = StyleLanguage(image).text
            } else {
                text = [labels.prefix(8).joined(separator: ", "), String((capture.user_note ?? "").prefix(240)),
                        capture.title, capture.description ?? "", capture.body, capture.reader_article?.text ?? ""]
                    .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let vector: [Float]?
            if let embedding, let vectorCache, !text.isEmpty {
                vector = (try? SemanticRanker.vectors(for: [String(text.prefix(512))], id: capture.id,
                    cache: vectorCache, embedding: embedding))?.first
            } else { vector = nil }
            if labels.isEmpty, capture.kind != "image" {
                labels = keywords(String(text.prefix(512)))
            }
            included.append(capture); styles.append(style); vectors.append(vector); labelsByCapture.append(labels)
        }
        let labelSets = labelsByCapture.map(Set.init)
        var neighbors = Array(repeating: [(Int, Double)](), count: included.count)
        if included.count > 1 {
            for i in 0..<(included.count - 1) {
                if Task.isCancelled { return Self() }
                for j in (i + 1)..<included.count {
                    let distance: Double
                    if let a = styles[i], let b = styles[j] {
                        let visual = a.distance(to: b)
                        guard visual < 0.4 else { continue }
                        let affinity = vectors[i].flatMap { x in vectors[j].flatMap { SemanticRanker.cosine(x, $0) } }
                        // Text can connect visually related images, never bridge unrelated layouts on its own.
                        distance = visual * (1 - 0.25 * max(0, (affinity ?? 0) - 0.5) * 2)
                        guard distance < 0.30 else { continue }
                    } else {
                        let shared = labelSets[i].intersection(labelSets[j]).count
                        let semantic = vectors[i].flatMap { a in vectors[j].flatMap { SemanticRanker.cosine(a, $0) } }
                        guard shared > 0 || (semantic ?? 0) >= 0.65 else { continue }
                        distance = 1 - max(Double(shared) / Double(max(1, min(labelSets[i].count, labelSets[j].count))),
                                           semantic ?? 0)
                    }
                    neighbors[i].append((j, distance)); neighbors[j].append((i, distance))
                }
            }
        }
        var edges: [(Int, Int)] = []
        for i in neighbors.indices {
            for (j, _) in neighbors[i].sorted(by: { $0.1 < $1.1 }).prefix(3) {
                let edge = (min(i, j), max(i, j))
                if !edges.contains(where: { $0.0 == edge.0 && $0.1 == edge.1 }) { edges.append(edge) }
            }
        }
        var positions = included.indices.map { i in
            let angle = Double(i) * 2.399963
            let radius = 25 * sqrt(Double(i))
            return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
        }
        // Bounded force layout makes nearby nodes reflect the strongest local similarities.
        for _ in 0..<90 {
            if Task.isCancelled { return Self() }
            var forces = Array(repeating: CGPoint.zero, count: positions.count)
            if positions.count > 1 {
                for i in 0..<(positions.count - 1) {
                    for j in (i + 1)..<positions.count {
                        let dx = positions[i].x - positions[j].x, dy = positions[i].y - positions[j].y
                        let d2 = max(100, dx * dx + dy * dy)
                        let force = min(3, 900 / d2)
                        let d = sqrt(d2)
                        forces[i].x += dx / d * force; forces[i].y += dy / d * force
                        forces[j].x -= dx / d * force; forces[j].y -= dy / d * force
                    }
                }
            }
            for (i, j) in edges {
                let dx = positions[j].x - positions[i].x, dy = positions[j].y - positions[i].y
                forces[i].x += dx * 0.006; forces[i].y += dy * 0.006
                forces[j].x -= dx * 0.006; forces[j].y -= dy * 0.006
            }
            for i in positions.indices {
                positions[i].x += forces[i].x - positions[i].x * 0.001
                positions[i].y += forces[i].y - positions[i].y * 0.001
            }
        }
        let extent = positions.reduce(into: CGSize(width: 1, height: 1)) { size, point in
            size.width = max(size.width, 2 * abs(point.x))
            size.height = max(size.height, 2 * abs(point.y))
        }
        var frequencies: [String: Int] = [:]
        for labels in labelsByCapture { for label in labels { frequencies[label, default: 0] += 1 } }
        let primary = labelsByCapture.indices.map { index -> String? in
            let labels = labelsByCapture[index]
            let repeated = labels.filter { (frequencies[$0] ?? 0) > 1 }
            if let style = styles[index] {
                // Prefer a shared, distinguishing style to a near-universal light/dark label.
                let specific = repeated.filter { (frequencies[$0] ?? 0) * 3 <= included.count * 2 }
                if let label = specific.first(where: { !style.labels.contains($0) }) ?? specific.last { return label }
                return style.labels.first
            }
            return labels.max { (frequencies[$0] ?? 0) < (frequencies[$1] ?? 0) }
        }
        var themeCounts: [String: Int] = [:]
        for theme in primary.compactMap({ $0 }) { themeCounts[theme, default: 0] += 1 }
        let themes = themeCounts.keys.sorted {
            let lhs = themeCounts[$0, default: 0], rhs = themeCounts[$1, default: 0]
            return lhs == rhs ? $0 < $1 : lhs > rhs
        }
        return Self(nodes: included.indices.map { GraphNode(capture: included[$0], position: positions[$0],
                        labels: labelsByCapture[$0], theme: primary[$0]) },
                    edges: edges, sampled: sampled, extent: extent, themes: themes)
    }

    private static func keywords(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        var counts: [String: Int] = [:]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            let word = text[range].lowercased()
            if tag == .noun, word.count >= 4 { counts[word, default: 0] += 1 }
            return true
        }
        return Array(counts.keys.sorted {
            let lhs = counts[$0, default: 0], rhs = counts[$1, default: 0]
            return lhs == rhs ? $0 < $1 : lhs > rhs
        }.prefix(4))
    }
}
