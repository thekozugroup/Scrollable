import Darwin
import NaturalLanguage
import SwiftUI

struct CaptureGraph: View {
    @ObservedObject var model: LibraryModel
    let openCapture: (String) -> Void
    private static let nodeLimit = 240

    @State private var kind = GraphKind.all
    @State private var space: String? = nil
    @State private var graph = GraphResult()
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
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("Capture type", selection: $kind) {
                    ForEach(GraphKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 140)
                Picker("Space", selection: $space) {
                    Text("Entire Library").tag(nil as String?)
                    ForEach(model.spaceRows, id: \.selector) { row in
                        Text(model.spaceMenuLabel(row)).tag(Optional(row.selector))
                    }
                }.accessibilityLabel("Filter graph by space").frame(maxWidth: 220)
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button("Reset View") { resetView() }
            }
            if !graph.nodes.isEmpty {
                Picker("Selected capture", selection: $selected) {
                    Text("Select a capture").tag(nil as String?)
                    ForEach(graph.nodes, id: \.capture.id) { node in
                        Text(node.capture.displayTitle).tag(Optional(node.capture.id))
                    }
                }
            }
            HStack(spacing: 12) {
                ForEach(Array(graph.themes.prefix(4)), id: \.self) { theme in
                    Label(theme.capitalized, systemImage: "circle.fill")
                        .foregroundStyle(color(for: theme))
                        .lineLimit(1)
                }
                Spacer()
                Text("Drag to explore · Pinch to zoom").foregroundStyle(.secondary)
            }.font(.caption)
            if let error {
                Text(error).foregroundStyle(.secondary)
            } else if !loading && graph.nodes.isEmpty {
                Text("No comparable captures in this selection.").foregroundStyle(.secondary)
            }
            GeometryReader { geometry in
                Canvas { context, size in
                    for edge in graph.edges {
                        let a = point(graph.nodes[edge.0], size: size)
                        let b = point(graph.nodes[edge.1], size: size)
                        var path = Path()
                        path.move(to: a); path.addLine(to: b)
                        let active = [graph.nodes[edge.0].capture.id, graph.nodes[edge.1].capture.id]
                            .contains(draggingNode ?? hovered ?? selected ?? "")
                        context.stroke(path, with: .color(.secondary.opacity(active ? 0.58 : 0.23)), lineWidth: active ? 1.5 : 1)
                    }
                    for node in graph.nodes {
                        let p = point(node, size: size)
                        let radius: CGFloat = node.capture.id == selected ? 10 : 7
                        let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                        let color = color(for: node.theme)
                        context.fill(Path(ellipseIn: rect), with: .color(color))
                        if node.capture.id == selected || node.capture.id == hovered {
                            context.stroke(Path(ellipseIn: rect.insetBy(dx: -3, dy: -3)), with: .color(color.opacity(0.65)), lineWidth: 2)
                            context.draw(Text(node.capture.displayTitle).font(.caption), at: CGPoint(x: p.x, y: p.y + 22), anchor: .top)
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    if !dragging {
                        dragging = true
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
                    if abs(value.translation.width) < 3 && abs(value.translation.height) < 3 {
                        selected = hit(value.location, size: geometry.size)?.capture.id
                    }
                    draggingNode = nil
                    dragging = false
                })
                .simultaneousGesture(MagnificationGesture().onChanged { value in
                    zoom = min(3, max(0.4, zoomOrigin * value))
                }.onEnded { _ in zoomOrigin = zoom })
                .onContinuousHover { phase in
                    guard !dragging else { return }
                    switch phase {
                    case .active(let location): hovered = hit(location, size: geometry.size)?.capture.id
                    case .ended: hovered = nil
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottomLeading) {
                    if let node = graph.nodes.first(where: { $0.capture.id == (draggingNode ?? hovered ?? selected) }) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(node.capture.displayTitle).font(.headline)
                                if !node.labels.isEmpty {
                                    Text(node.labels.prefix(4).joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                if let note = node.capture.user_note, !note.isEmpty {
                                    Text(note).lineLimit(3).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Button("Open Capture") { openCapture(node.capture.id) }
                        }
                        .padding(10)
                        .background(.background, in: RoundedRectangle(cornerRadius: 8))
                        .padding(8)
                    }
                }
            }
            if graph.sampled {
                Text("Showing up to \(Self.nodeLimit) recent captures. Filter by space to narrow the graph.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .onChange(of: model.spaceRows.map(\.selector)) { _, spaces in
            if let space, !spaces.contains(space) { self.space = nil }
        }
        .task(id: Request(vault: model.vault, kind: kind, space: space, revision: model.overviewRevision)) {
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

    private func color(for theme: String?) -> Color {
        guard let theme, let index = graph.themes.firstIndex(of: theme) else { return .secondary }
        return Self.themeColors[index % Self.themeColors.count]
    }

    private func resetView() {
        offset = .zero; zoom = 1; zoomOrigin = 1
        draggingNode = nil; dragging = false
        nodeOffsets.removeAll(); velocities.removeAll()
        motion += 1
    }

    private func stepMotion() -> Bool {
        let ids = graph.nodes.map(\.capture.id)
        let displacements = ids.map { nodeOffsets[$0] ?? .zero }
        var forces = displacements.map { CGSize(width: -0.037 * $0.width, height: -0.037 * $0.height) }
        for (a, b) in graph.edges {
            let dx = (displacements[b].width - displacements[a].width) * 0.14
            let dy = (displacements[b].height - displacements[a].height) * 0.14
            forces[a].width += dx; forces[a].height += dy
            forces[b].width -= dx; forces[b].height -= dy
        }
        var moving = false
        for (index, id) in ids.enumerated() where id != draggingNode {
            let force = forces[index]
            let old = velocities[id] ?? .zero
            let next = CGSize(width: (old.width + force.width) * 0.68, height: (old.height + force.height) * 0.68)
            let delta = CGSize(width: displacements[index].width + next.width, height: displacements[index].height + next.height)
            if hypot(delta.width, delta.height) + hypot(next.width, next.height) > 0.06 { moving = true }
            velocities[id] = next
            nodeOffsets[id] = delta
        }
        return moving
    }

    private func point(_ node: GraphNode, size: CGSize) -> CGPoint {
        let delta = nodeOffsets[node.capture.id] ?? .zero
        let fit = min(1, max(1, size.width - 64) / graph.extent.width, max(1, size.height - 64) / graph.extent.height)
        return CGPoint(x: size.width / 2 + (node.position.x * fit + delta.width) * zoom + offset.width,
                       y: size.height / 2 + (node.position.y * fit + delta.height) * zoom + offset.height)
    }

    private func hit(_ location: CGPoint, size: CGSize) -> GraphNode? {
        graph.nodes.reversed().first { node in
            let p = point(node, size: size)
            return hypot(p.x - location.x, p.y - location.y) < 14
        }
    }

    private func load() async {
        loading = true; error = nil; graph = GraphResult(); selected = nil; hovered = nil
        resetView()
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
            graph = result; loading = false
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            self.error = "Could not load graph: \(error.localizedDescription)"; loading = false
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
        let styleCache = SearchFeatureCache(vault: vault, namespace: "graph-visual-styles-v1")
        let embedding = NLEmbedding.sentenceEmbedding(for: .english)
        let vectorCache = embedding.map { SearchFeatureCache(vault: vault, namespace: "graph-theme-en-r\($0.revision)") }
        var included: [Capture] = []
        var styles: [VisualStyleDescriptors?] = []
        var vectors: [[Float]?] = []
        var labelsByCapture: [[String]] = []
        for capture in captures where !capture.trashed {
            if Task.isCancelled { return Self() }
            var labels = capture.tags
            var style: VisualStyleDescriptors?
            if capture.kind == "image", fd >= 0, let path = capture.file {
                let file = URL(fileURLWithPath: path)
                if file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == directory.path {
                    style = try? VisualFeaturePrint.cached(id: capture.id, name: file.lastPathComponent,
                        directory: fd, cache: styleCache, decode: { data in
                            guard let value = try? JSONDecoder().decode(VisualStyleDescriptors.self, from: data),
                                  value.values.count == 12,
                                  value.values.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
                            return value
                        }) { bitmap, _ in
                            let value = try VisualStyleDescriptors.make(bitmap)
                            return (value, try? JSONEncoder().encode(value))
                        }
                    labels = (style?.labels ?? []) + labels
                }
            }
            var seen = Set<String>()
            labels = labels.map { $0.lowercased() }.filter { !$0.isEmpty && seen.insert($0).inserted }
            let text = [labels.prefix(8).joined(separator: ", "), String((capture.user_note ?? "").prefix(240)),
                        capture.title, capture.description ?? "", capture.body, capture.reader_article?.text ?? ""]
                .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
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
                    let shared = labelSets[i].intersection(labelSets[j]).count
                    let semantic = vectors[i].flatMap { a in vectors[j].flatMap { SemanticRanker.cosine(a, $0) } }
                    let visual = styles[i].flatMap { a in styles[j].map { a.distance(to: $0) } }
                    guard shared > 0 || (semantic ?? 0) >= 0.65 || (visual ?? .infinity) < 0.20 else { continue }
                    let themeDistance = 1 - max(Double(shared) / Double(max(1, min(labelSets[i].count, labelSets[j].count))),
                                                semantic ?? 0)
                    let distance = visual.map { 0.8 * $0 + 0.2 * themeDistance } ?? themeDistance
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
        let primary = labelsByCapture.indices.map { index in
            let labels = styles[index]?.labels ?? labelsByCapture[index]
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
