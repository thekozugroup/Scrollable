import SwiftUI

// Place related nodes near each other in a fixed-size overview. Exact membership and
// neighbors are calculated before layout, independently of the window's dimensions.
struct GraphLayout {
    let centers: [CGPoint]
    let links: [GraphLink]

    init(size: CGSize, count: Int, links: [GraphLink], styles: Bool, pinned: Bool = false) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let w = max(1, size.width - 22), h = max(1, size.height - 16)
        guard count > 1 else { centers = count == 1 ? [center] : []; self.links = []; return }
        if pinned && !styles {
            let positions = Self.orbit(center: center, size: size, count: count)
            centers = positions
            // Every satellite is an actual match to the anchor. Keep the most useful
            // cross-links, not every possible pair within a family of similar images.
            let visible = links.filter { $0.from < positions.count && $0.to < positions.count }
            let local = visible.filter { edge in
                guard edge.from > 0, edge.to > 0 else { return false }
                let a = positions[edge.from], b = positions[edge.to]
                return hypot(a.x - b.x, a.y - b.y) < 152
            }
            self.links = visible.filter { $0.from == 0 } + GraphLink.strongest(local, count: positions.count)
            return
        }

        let cell = styles ? CGSize(width: 151, height: 106) : CGSize(width: 92, height: 89)
        let cols = min(10, max(1, Int(w / cell.width)))
        let rows = min(7, max(1, Int(h / cell.height)))
        let capacity = max(1, Int(w * h / (styles ? 32_000 : 16_000)))
        let n = min(count, styles ? 16 : 30, min(cols * rows, max(3, capacity)))
        let shown = GraphLink.strongest(links, count: n)
        let dx = min(cell.width * 1.55, w / CGFloat(cols))
        let dy = min(cell.height * 1.60, h / CGFloat(rows))
        var slots = (0..<(rows * cols)).map { i -> CGPoint in
            let x = CGFloat(i % cols) - CGFloat(cols - 1) / 2
            let y = CGFloat(i / cols) - CGFloat(rows - 1) / 2
            return CGPoint(x: center.x + x * dx, y: center.y + y * dy)
        }
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        slots.sort { distance($0, center) < distance($1, center) }
        var positions = [CGPoint](), homes = [CGPoint]()
        for i in 0..<n {
            let anchors = shown.filter { max($0.from, $0.to) == i }
            func score(_ p: CGPoint) -> CGFloat {
                var cost = distance(p, center) * 0.36
                for edge in anchors {
                    cost += distance(p, positions[min(edge.from, edge.to)]) * edge.strength
                }
                return cost
            }
            let best = slots.indices.min { score(slots[$0]) < score(slots[$1]) }!
            var p = slots.remove(at: best)
            homes.append(p)
            p.x += sin(Double(i * 11 + 1)) * 12
            p.y += cos(Double(i * 17)) * 14
            positions.append(p)
        }

        let half = CGSize(width: styles ? 74 : 37, height: styles ? 48 : 37)
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: min(half.width + 5, center.x), dy: min(half.height + 5, center.y))
        for step in 0..<32 {
            var delta = [CGSize](repeating: .zero, count: n)
            for edge in shown where step < 19 {
                let a = positions[edge.from], b = positions[edge.to]
                let spring = (distance(a, b) - cell.width) * 0.027 * edge.strength / max(1, distance(a, b))
                let x = (a.x - b.x) * spring, y = (a.y - b.y) * spring
                delta[edge.from].width -= x; delta[edge.to].width += x
                delta[edge.from].height -= y; delta[edge.to].height += y
            }
            for i in positions.indices {
                for j in positions.indices where i < j {
                    let a = positions[i], b = positions[j]
                    let x = a.x - b.x, y = a.y - b.y
                    let collideX = half.width * 2 - abs(x), collideY = half.height * 2 - abs(y)
                    if collideX > 0 && collideY > 0 {
                        if collideX < collideY {
                            let shift = (x < 0 ? -1.0 : 1.0) * collideX * 0.52
                            delta[i].width += shift; delta[j].width -= shift
                        } else {
                            let shift = (y < 0 ? -1.0 : 1.0) * collideY * 0.52
                            delta[i].height += shift; delta[j].height -= shift
                        }
                    } else if step < 19 {
                        let repulsion = min(0.12, 125 / max(1, x * x + y * y))
                        delta[i].width += x * repulsion; delta[j].width -= x * repulsion
                        delta[i].height += y * repulsion; delta[j].height -= y * repulsion
                    }
                }
            }
            for i in positions.indices {
                positions[i].x = max(bounds.minX, min(bounds.maxX, positions[i].x + delta[i].width))
                positions[i].y = max(bounds.minY, min(bounds.maxY, positions[i].y + delta[i].height))
            }
        }
        // A very short window can constrain a whole row against both edges.
        if positions.indices.contains(where: { i in
            positions.indices.contains { j in
                j < i && abs(positions[i].x - positions[j].x) < half.width * 2 - 2
                    && abs(positions[i].y - positions[j].y) < half.height * 2 - 1
            }
        }) { positions = homes }
        if let left = positions.map(\.x).min(), let right = positions.map(\.x).max(),
           let top = positions.map(\.y).min(), let bottom = positions.map(\.y).max() {
            let x = center.x - (left + right) / 2, y = center.y - (top + bottom) / 2
            positions = positions.map { CGPoint(x: $0.x + x, y: $0.y + y) }
        }
        // A line through a third card looks like a connection that doesn't exist.
        self.links = shown.filter { link in
            let a = positions[link.from], b = positions[link.to]
            let x = b.x - a.x, y = b.y - a.y
            for i in positions.indices where i != link.from && i != link.to {
                let p = positions[i]
                let t = ((p.x - a.x) * x + (p.y - a.y) * y) / max(1, x * x + y * y)
                if (0...1).contains(t), hypot(p.x - a.x - t * x, p.y - a.y - t * y) < 38 { return false }
            }
            return true
        }
        centers = positions
    }

    private static func orbit(center: CGPoint, size: CGSize, count: Int) -> [CGPoint] {
        let maxX = min(370, size.width / 2 - 49)
        let maxY = min(265, size.height / 2 - 47)
        var nodes = [center]
        guard maxX > 89, maxY > 0 else { return nodes }
        if maxY < 100 {
            if count == 4, maxY >= 52 {
                let x = min(maxX, 174)
                return nodes + [CGPoint(x: center.x - x, y: center.y),
                                CGPoint(x: center.x + x, y: center.y - maxY * 0.92),
                                CGPoint(x: center.x + x, y: center.y + maxY * 0.92)]
            }
            // Pair the two sides in short windows where a full circle would obscure the center.
            let pairs = min((count - 1) / 2, maxY >= 52 ? 2 : 1)
            let x = min(maxX, 174)
            if pairs == 0 { nodes.append(CGPoint(x: center.x + x, y: center.y)) }
            for i in 0..<pairs {
                let y = pairs == 1 ? 0 : (i == 0 ? -maxY : maxY) * 0.92
                nodes.append(CGPoint(x: center.x + x, y: center.y + y))
                nodes.append(CGPoint(x: center.x - x, y: center.y + y))
            }
            return nodes
        }
        // Fit a complete ring. Dropping individual colliding nodes makes the layout lopsided.
        func ring(_ limit: Int, x: CGFloat, y: CGFloat, phase: CGFloat) {
            for n in stride(from: min(limit, count - nodes.count), through: 1, by: -1) {
                for angle in [phase, phase + .pi / CGFloat(n)] {
                    var row = nodes
                    for i in 0..<n {
                        let a = 2 * .pi * CGFloat(i) / CGFloat(n) + angle
                        let p = CGPoint(x: center.x + x * cos(a), y: center.y + y * sin(a))
                        guard row.allSatisfy({ abs(p.x - $0.x) > 89 || abs(p.y - $0.y) > 89 }) else { break }
                        row.append(p)
                    }
                    if row.count == nodes.count + n { nodes = row; return }
                }
            }
        }
        let wide = maxY > 182 && maxX > 205 && count > 7
        if wide { ring(6, x: min(158, maxX * 0.49), y: min(125, maxY * 0.54), phase: 0) }
        ring(14, x: wide ? maxX : min(226, maxX), y: wide ? maxY : min(166, maxY), phase: wide ? .pi / 2 : 0)
        return nodes
    }
}

struct GraphArtwork: View {
    let item: GraphEntry
    var tint: Color = .secondary

    var body: some View {
        if let file = item.source.file, item.visualIssue == nil {
            CaptureThumbnail(path: file, version: item.version).id(file)
                .background(Color(nsColor: .controlBackgroundColor))
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: item.visualIssue == nil ? LibraryCaptureTypes.icon(for: item.source.kind) : "exclamationmark.triangle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(tint).layoutPriority(1)
                Text(verbatim: item.title)
                    .font(.system(size: 10, weight: .medium))
                    .multilineTextAlignment(.leading)
                    .lineLimit(3).minimumScaleFactor(0.90)
                    .foregroundStyle(.primary)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tint.opacity(0.10))
            .accessibilityHidden(true)
        }
    }
}

struct GraphCamera: Equatable {
    var scale: CGFloat = 1
    var offset = CGSize.zero

    mutating func zoom(to target: CGFloat) {
        let adjusted = min(2.6, max(0.90, target))
        offset = CGSize(width: offset.width * adjusted / scale, height: offset.height * adjusted / scale)
        scale = adjusted
    }
}

struct GraphBoard: View {
    let layout: GraphLayout
    let overview: GraphOverview
    let neighbors: GraphNeighbors
    let styles: Bool
    let selected: String?
    let kept: Set<String>
    @Binding var camera: GraphCamera
    @Binding var hover: String?
    let select: (Int) -> Void
    let refine: (GraphLink) -> Void
    let keep: (GraphEntry) -> Void
    let open: (String) -> Void
    @State private var highlightedEdge: Int?
    @State private var origin: GraphCamera?
    @State private var moving: Int?
    @State private var motion: Int = 0
    @State private var offsets: [Int: CGSize] = [:]
    @State private var dropTime = ContinuousClock.now - .seconds(1)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var surface: Color { scheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(white: 0.985) }
    private static let colors: [Color] = [.indigo, .teal, .orange, .blue, .pink, .purple, .green]
    private func id(_ i: Int) -> String { styles ? overview.topics[i].id : neighbors.entries[i].id }
    private func tint(_ i: Int) -> Color {
        let name = styles ? id(i) : neighbors.entries[i].traits.first ?? ""
        let code = name.utf8.reduce(0) { ($0 * 31 + Int($1)) % Self.colors.count }
        return Self.colors[code]
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let points = layout.centers.indices.map { point($0, in: size) }
            let active = moving ?? points.indices.first { id($0) == hover }
            let adjacent = Set(layout.links.compactMap { link in
                link.from == active ? link.to : link.to == active ? link.from : nil
            })
            ZStack {
                surface.contentShape(Rectangle()).gesture(pan)
                Canvas { context, _ in
                    for (index, link) in layout.links.enumerated() {
                        let lit = link.from == active || link.to == active || index == highlightedEdge
                        let bold = contrast == .increased
                        let strength = (styles ? 0.25 : 0.10) + 0.28 * link.strength
                        let color: Color = lit ? .accentColor : .secondary
                        let alpha = lit ? 0.83 : active != nil ? 0.065 : bold ? 0.65 : strength
                        var path = Path()
                        path.move(to: points[link.from])
                        path.addLine(to: points[link.to])
                        context.stroke(path, with: .color(color.opacity(alpha)),
                                       lineWidth: lit ? 2.3 : 0.66 + (styles ? 1.8 : 1) * link.strength)
                    }
                }.allowsHitTesting(false)
                if styles {
                    ForEach(layout.links.indices, id: \.self) { i in
                        pair(i, points: points)
                    }
                }
                ForEach(points.indices, id: \.self) { i in
                    let hot = active == i
                    let dim = active != nil && !hot && !adjacent.contains(i)
                    node(i, hot: hot)
                        .id(id(i))
                        .scaleEffect(min(1.30, camera.scale) * (hot && !reduceMotion ? 1.045 : 1))
                        .opacity(dim ? (contrast == .increased ? 0.7 : 0.43) : 1)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: dim)
                        .position(points[i])
                        .zIndex(hot ? 2 : 1)
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "graph")
            .simultaneousGesture(MagnificationGesture().onChanged { value in
                if origin == nil { origin = camera }
                camera.zoom(to: (origin?.scale ?? 1) * value)
            }.onEnded { _ in origin = nil })
        }
        .clipped()
        .onDisappear { hover = nil }
        .task(id: motion) { await animate() }
    }

    private var pan: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("graph"))
            .onChanged { event in
                if origin == nil { origin = camera }
                let start = origin?.offset ?? .zero
                camera.offset = CGSize(width: start.width + event.translation.width, height: start.height + event.translation.height)
            }
            .onEnded { _ in origin = nil }
    }

    private func point(_ i: Int, in size: CGSize) -> CGPoint {
        let p = layout.centers[i]
        let delta = offsets[i] ?? .zero
        return CGPoint(x: (p.x - size.width / 2) * camera.scale + size.width / 2 + camera.offset.width + delta.width,
                       y: (p.y - size.height / 2) * camera.scale + size.height / 2 + camera.offset.height + delta.height)
    }

    private func styleNode(_ i: Int, name: String, hot: Bool) -> some View {
        let topic = overview.topics[i]
        let frames = topic.examples
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(spacing: 7) {
            ZStack {
                ForEach(Array(frames.indices.reversed()), id: \.self) { index in
                    let direction: CGFloat = index == 0 ? 0 : index == 1 ? 1 : -1
                    GraphArtwork(item: overview.entries[frames[index]], tint: tint(i))
                        .frame(width: 50, height: 54)
                        .clipShape(shape)
                        .padding(2)
                        .background(Color(nsColor: .controlBackgroundColor), in: shape)
                        .overlay { shape.strokeBorder(hot && index == 0 ? Color.accentColor : .primary.opacity(0.13),
                                                      lineWidth: hot && index == 0 ? 1.5 : 0.75) }
                        .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.11), radius: 3, y: 1.5)
                        .rotationEffect(.degrees(direction * (hot ? 14 : 10)))
                        .offset(x: direction * (hot ? 18 : 12), y: direction == 0 ? 0 : 3)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: hot)
            HStack(spacing: 5) {
                Text(name).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                Text(topic.count, format: .number).font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary).fixedSize()
            }
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(surface.opacity(0.97), in: Capsule())
        }
        .frame(maxWidth: 144)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func pair(_ i: Int, points: [CGPoint]) -> some View {
        let link = layout.links[i]
        let a = points[link.from], b = points[link.to]
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let name = "\(id(link.from)) and \(id(link.to))"
        let hot = highlightedEdge == i
        let clear = layout.links.prefix(i).allSatisfy { prior in
            let other = CGPoint(x: (points[prior.from].x + points[prior.to].x) / 2,
                                y: (points[prior.from].y + points[prior.to].y) / 2)
            return abs(other.x - mid.x) >= 54 || abs(other.y - mid.y) >= 34
        }
        if clear && points.allSatisfy({ abs($0.x - mid.x) > 76 || abs($0.y - mid.y) > 60 }) {
            Button { refine(link) } label: {
                Text(link.overlap, format: .number)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .padding(.horizontal, 6).frame(minWidth: 21, minHeight: 20)
                    .foregroundStyle(hot ? Color.white : .secondary)
                    .background(hot ? Color.accentColor : surface, in: Capsule())
                    .overlay { Capsule().strokeBorder(.primary.opacity(0.12)) }
                    .opacity(hot || hover == id(link.from) || hover == id(link.to) ? 1 : 0.85)
                    .padding(4).contentShape(Capsule())
            }.buttonStyle(.plain)
            .position(mid)
            .onHover { inside in
                if inside { highlightedEdge = i }
                else if highlightedEdge == i { highlightedEdge = nil }
            }
            .help("Show \(link.overlap) matching \(name)")
            .accessibilityLabel("Filter by \(name), \(link.overlap) captures")
        }
    }

    private func node(_ i: Int, hot: Bool) -> some View {
        let item = styles ? overview.entries[overview.topics[i].examples[0]] : neighbors.entries[i]
        let pinned = !styles && selected == item.id
        let picked = !styles && kept.contains(item.id)
        let name = styles ? overview.topics[i].id.capitalized : item.title
        let ink = tint(i)
        let size: CGFloat = pinned ? 91 : selected != nil && i <= 6 ? 72 : 59
        let shape = RoundedRectangle(cornerRadius: pinned ? 19 : 13, style: .continuous)
        return Button {
            guard moving == nil, dropTime.duration(to: .now) > .milliseconds(100) else { return }
            if !styles && (NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags).contains(.command) { keep(item) }
            else if !styles && NSApp.currentEvent?.type == .leftMouseUp && NSApp.currentEvent?.clickCount == 2 { open(item.id) }
            else { select(i) }
        } label: {
            if styles {
                styleNode(i, name: name, hot: hot)
            } else {
                GraphArtwork(item: item, tint: ink)
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(.primary.opacity(0.13), lineWidth: 0.75) }
                    .padding(3)
                    .background(surface, in: shape)
                    .overlay {
                        let color = (pinned || picked || hot) ? Color.accentColor : .primary.opacity(0.14)
                        shape.strokeBorder(color, lineWidth: (pinned || picked || hot) ? 2.5 : 1)
                    }
                    .shadow(color: .black.opacity(scheme == .dark ? 0.24 : 0.08), radius: 4, y: 2)
                    .overlay(alignment: .topTrailing) {
                        if picked {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor).font(.system(size: 17))
                        }
                    }
            }
        }
        .buttonStyle(LibraryPressStyle())
        .help(styles ? "\(name) · \(overview.topics[i].count) captures" : item.help)
        .accessibilityLabel(styles ? "Filter by \(name), \(overview.topics[i].count) captures" : name)
        .accessibilityValue(picked ? "Kept" : pinned ? "Selected" : "")
        .contextMenu {
            if styles {
                Button("Filter by \(name)") { select(i) }
                ForEach(layout.links.indices, id: \.self) { edge in
                    let link = layout.links[edge]
                    if link.from == i || link.to == i {
                        let related = id(link.from == i ? link.to : link.from)
                        Button("With \(related) · \(link.overlap)") { refine(link) }
                    }
                }
            } else {
                Button("Open Capture") { open(item.id) }
                Button(picked ? "Remove from Selection" : "Add to Selection") { keep(item) }
            }
        }
        .onHover { inside in
            if inside { hover = id(i) } else if hover == id(i) { hover = nil }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("graph")).onChanged { value in
            if moving == nil { moving = i; motion += 1 }
            offsets[i] = value.translation
        }.onEnded { _ in
            moving = nil
            dropTime = .now
            if reduceMotion { offsets.removeAll() }
        })
    }

    @MainActor private func animate() async {
        guard !reduceMotion, motion != 0 else { return }
        var velocities: [Int: CGSize] = [:]
        var frames = 0
        while !Task.isCancelled && frames < 90 {
            if moving == nil { frames += 1 }
            let old = offsets
            var forces = old.mapValues { CGSize(width: -0.055 * $0.width, height: -0.055 * $0.height) }
            for edge in layout.links {
                let a = old[edge.from] ?? .zero, b = old[edge.to] ?? .zero
                let gain = 0.055 + edge.strength * 0.055
                let x = (b.width - a.width) * gain, y = (b.height - a.height) * gain
                forces[edge.from, default: .zero].width += x
                forces[edge.from, default: .zero].height += y
                forces[edge.to, default: .zero].width -= x
                forces[edge.to, default: .zero].height -= y
            }
            var next = old
            var movingFast = false
            for (i, force) in forces where i != moving {
                let v = velocities[i] ?? .zero, last = old[i] ?? .zero
                let speed = CGSize(width: (v.width + force.width) * 0.70, height: (v.height + force.height) * 0.70)
                velocities[i] = speed
                let shift = CGSize(width: last.width + speed.width, height: last.height + speed.height)
                next[i] = shift
                if hypot(speed.width, speed.height) + hypot(shift.width, shift.height) > 0.08 { movingFast = true }
            }
            if moving == nil && !movingFast { break }
            offsets = next
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        }
        if !Task.isCancelled { offsets.removeAll() }
    }
}
