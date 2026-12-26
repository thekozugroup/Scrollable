import Foundation
import NaturalLanguage

@main
enum GraphFixture {
    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let vault = root.appendingPathComponent("graph-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: vault) }
        func image(_ title: String, _ subject: Int, _ tags: [String], _ note: String) async throws {
            let card = root.appendingPathComponent("design-cards/style-0-subject-\(subject).png")
            _ = try await VaultRPC.call("save", ["kind": "image", "file": card.path, "title": title,
                                                  "spaces": ["Print"], "tags": tags, "user_note": note], vault: vault)
        }
        try await image("Café", 0, ["Serif", "Horse", "Gradient"], "Like grids but avoid gradients.")
        try await image("Poster", 1, ["Serif", "Grid"], "Fine lines.")
        try await image("Book", 2, ["Sans-serif"], "Like grids. Avoid shadows.")
        _ = try await VaultRPC.call("save", ["kind": "note", "title": "Research", "body": "Grid and serif."], vault: vault)
        let all = try await GraphEntry.load(vault: vault, space: nil, progress: { _ in })
        let scoped = try await GraphEntry.load(vault: vault, space: "Print", previous: all, progress: { _ in })
        precondition(all.count == 4 && scoped.count == 3 && scoped.allSatisfy { $0.appearance != nil })
        let cafe = GraphFilter(kind: .images, query: "CAFE horse").apply(to: all)
        precondition(cafe.count == 1 && cafe[0].title == "Café")
        precondition(cafe[0].traits.contains("grid") && !cafe[0].traits.contains("gradients"))
        precondition(!cafe[0].traits.contains("horse"))
        precondition(GraphFilter.Kind.classify("url") == .links && GraphFilter.Kind.classify("article") == .links)
        precondition(GraphFilter.Kind.classify("video") == .other && GraphFilter.Kind.classify("pdf") == .text)
        let note = GraphFilter(kind: .text).apply(to: all)
        precondition(note.count == 1 && note[0].title == "Research")
        let overview = GraphOverview(entries: all)
        for link in overview.links {
            let names = [overview.topics[link.from].id, overview.topics[link.to].id]
            precondition(GraphFilter(traits: names).apply(to: all).count == link.overlap)
        }
        let joint = GraphFilter(kind: .images, traits: ["serif", "grid"]).apply(to: all)
        precondition(joint.count == 2 && joint.last?.id == cafe[0].id)
        let focused = try await GraphNeighbors.make(scoped, anchor: cafe[0].id, vault: vault)
        precondition(focused.entries.first?.id == cafe[0].id && !focused.usedImageVectors)
        precondition(focused.entries.count > 1 && focused.entries.dropFirst().allSatisfy { focused.explanations[$0.id] != nil })
        let empty = try await GraphNeighbors.make([], anchor: nil, vault: vault)
        precondition(empty.entries.isEmpty && empty.links.isEmpty)

        let session = GraphSession()
        session.focus(scoped[0])
        session.focus(scoped[1])
        session.back()
        precondition(session.selected == scoped[0].id && session.trail.isEmpty)
        session.pick(note[0].id)
        session.pick(cafe[0].id)
        let pending = Task<Void, Never> {}
        session.comparison = pending
        session.filter.kind = .images
        precondition(pending.isCancelled && session.comparison == nil)
        precondition(session.selected == nil && session.picks.count == 2)
        session.review = true
        session.focus(note[0])
        precondition(session.selected == note[0].id && session.filter == GraphFilter() && !session.review)
        _ = try await VaultRPC.call("bulk_organize", ["action": "add_space", "name": "Board", "ids": session.picks], vault: vault)
        let board = try await GraphEntry.load(vault: vault, space: "Board", previous: all, progress: { _ in })
        precondition(Set(board.map(\.id)) == Set(session.picks))
        let ids = all.map(\.id)
        let neighbors = ReaderNeighbors(id: ids[1], order: ids.dropFirst())
        precondition(neighbors.previous == nil && neighbors.next == ids[2])
        let changing = Task<Void, Never> {}
        session.comparison = changing
        session.pick("another")
        precondition(changing.isCancelled)
        session.cached = all
        session.space = "Board"
        precondition(session.selected == nil && session.picks.isEmpty && session.cached.isEmpty)
        let file = URL(fileURLWithPath: cafe[0].source.file!)
        try Data("unreadable".utf8).write(to: file, options: .atomic)
        let broken = try await GraphEntry.load(vault: vault, space: nil, previous: all, progress: { _ in })
        precondition(broken.first { $0.id == cafe[0].id }?.visualIssue != nil)
        try FileManager.default.removeItem(at: file)
        let missing = try await GraphEntry.load(vault: vault, space: nil, previous: broken, progress: { _ in })
        precondition(missing.first { $0.id == cafe[0].id }?.visualIssue?.contains("unavailable") == true)
        precondition(note[0].visualIssue == nil)
        try await checkRelatedNotes(vault)
        try await checkLayout(vault)
        print("Graph filters, links, focused captures, reader order, mixed selections and layout passed.")
    }

    static func checkRelatedNotes(_ vault: URL) async throws {
        guard NLEmbedding.sentenceEmbedding(for: .english) != nil,
              NLEmbedding.wordEmbedding(for: .english) != nil else { return }
        func note(_ id: Int, title: String) -> GraphEntry {
            GraphEntry(.init(seq: Int64(id), id: String(id), title: title, kind: "note", excerpt: "",
                             tags: [], file: nil, note: nil, description: nil), appearance: nil)
        }
        let start = note(0, title: "Bicycles racing down a road")
        let end = note(99, title: "Cyclists biking along the highway")
        let other = (1...64).map { note($0, title: "Investment management and retirement accounts") }
        precondition(start.keywords.isDisjoint(with: end.keywords))
        let focused = try await GraphNeighbors.make([start] + other + [end], anchor: start.id, vault: vault)
        precondition(focused.entries.map(\.id) == [start.id, end.id])
    }

    static func checkLayout(_ vault: URL) async throws {
        let items = (0..<85).map { i in
            GraphEntry(.init(seq: Int64(i), id: String(i), title: "Item \(i)", kind: "image",
                             excerpt: "", tags: ["serif"], file: nil, note: nil, description: nil), appearance: nil)
        }
        let sample = try await GraphNeighbors.make(items, anchor: nil, vault: vault)
        precondition(sample.entries.count == GraphNeighbors.maximum && sample.entries.last?.id == items.last?.id)
        let four = GraphLayout(size: CGSize(width: 492, height: 225), count: 4, links: [], styles: false, pinned: true)
        precondition(four.centers.count == 4)
        for w in [390, 492, 640, 900, 1440] {
            for h in [179, 227, 259, 320, 490, 720] {
                for mode in 0..<3 {
                    let size = CGSize(width: w, height: h)
                    let layout = GraphLayout(size: size, count: sample.entries.count, links: sample.links,
                                             styles: mode == 0, pinned: mode == 2)
                    let points = layout.centers
                    let half = CGSize(width: mode == 0 ? 71 : 34, height: mode == 0 ? 47 : 34)
                    for (i, p) in points.enumerated() {
                        precondition(p.x >= half.width && p.x <= size.width - half.width)
                        precondition(p.y >= half.height && p.y <= size.height - half.height)
                        for other in points.prefix(i) {
                            precondition(abs(p.x - other.x) >= 2 * half.width || abs(p.y - other.y) >= 2 * half.height)
                        }
                    }
                    if mode == 2 {
                        precondition(points.first == CGPoint(x: size.width / 2, y: size.height / 2))
                        precondition(points.contains { $0.x < size.width / 2 } && points.contains { $0.x > size.width / 2 })
                    }
                }
            }
        }
    }
}
