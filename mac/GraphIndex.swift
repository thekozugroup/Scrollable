import Darwin
import Foundation
import NaturalLanguage

struct GraphEntry: Identifiable, Sendable {
    struct Input: Decodable, Equatable, Sendable {
        let seq: Int64
        let id, title, kind, excerpt: String
        let tags: [String]
        let file, note, description: String?
    }

    let source: Input
    let appearance: ImageAppearance?
    let version: LibraryImages.Version?
    let traits: [String]
    let text: String
    let searchable: String
    let keywords: Set<String>
    var id: String { source.id }
    var title: String { source.title.isEmpty ? "Untitled" : source.title }
    var image: Bool { source.kind == "image" }
    var visualIssue: String? {
        guard image, appearance == nil || source.file == nil else { return nil }
        return source.file == nil ? "File unavailable · metadata only" : "Unreadable image · metadata only"
    }
    var help: String { [title, visualIssue, source.note].compactMap { $0 }.joined(separator: "\n") }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }

    init(_ input: Input, appearance: ImageAppearance?, version: LibraryImages.Version? = nil) {
        self.version = version
        source = input
        self.appearance = appearance
        let visual = input.kind == "image"
        let language = StyleLanguage(StyleImage(id: input.id, name: "", tags: input.tags, note: input.note,
                                                description: input.description, preference: nil))
        let subject = visual ? "" : input.title + " " + input.excerpt
        let bodyTerms = visual ? Set<String>() : Set(StyleLanguage.words(subject))
        let terms = language.positive.union(bodyTerms).subtracting(language.avoided)
        keywords = Set(terms.filter { $0.count > 3 })
        var labels = StyleLanguage.traitNames(terms, limit: 8).map(Self.label)
        if let appearance {
            for label in appearance.labels {
                if language.avoided.isEmpty || language.avoided.isDisjoint(with: StyleLanguage.words(label)) {
                    labels.append(Self.label(label))
                }
            }
        }
        // Text can supply its own topics. Image titles, filenames and subject tags are searchable,
        // but a recurring object or a preference vote isn't a visual style.
        let content = (language.text + " " + subject).trimmingCharacters(in: .whitespacesAndNewlines)
        if !visual {
            labels += input.tags.prefix(4).compactMap { tag in
                let tag = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !tag.isEmpty, language.avoided.isDisjoint(with: StyleLanguage.words(tag)) else { return nil }
                let canonical = StyleLanguage.traitNames(Set(StyleLanguage.words(tag)))
                return canonical.count == 1 ? Self.label(canonical[0]) : Self.normalized(tag)
            }
            if labels.isEmpty { labels = Self.keywords(String(content.prefix(512))) }
        }
        text = String(content.prefix(512))
        var seen = Set<String>()
        traits = labels.filter { seen.insert($0).inserted }
        searchable = Self.normalized([input.title, input.tags.joined(separator: " "), input.description ?? "",
                                      input.note ?? "", input.excerpt, traits.joined(separator: " ")].joined(separator: " "))
    }

    private static func label(_ term: String) -> String {
        switch term {
        case "open space": "white space"
        case "light", "dark": term + " palette"
        case "muted", "vibrant": term + " colors"
        case "vertical", "horizontal": term + " structure"
        default: term
        }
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

    static func load(vault: URL, space: String?, previous: [Self] = [],
                     preview: @Sendable ([Self]) async -> Void = { _ in },
                     progress: @Sendable (Int) async -> Void) async throws -> [Self] {
        let existing = Dictionary(previous.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let directory = vault.resolvingSymlinksInPath().standardizedFileURL.appendingPathComponent("files", isDirectory: true)
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        defer { if fd >= 0 { close(fd) } }
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(ImageSimilarityMode.composition.cacheSuffix)")
        let visual = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(ImageSimilarityMode.visual.cacheSuffix)")
        var args = [String: Any]()
        if let space { args["space"] = space }
        var entries: [Self] = []
        var lastReport = ContinuousClock.now
        while true {
            try Task.checkCancellation()
            let data = try await VaultRPC.call("graph_inputs", args, vault: vault)
            let page = try JSONDecoder().decode([Input].self, from: data)
            guard let last = page.last else { break }
            if let before = entries.last?.source.seq, last.seq >= before { throw CocoaError(.fileReadCorruptFile) }
            for item in page {
                try Task.checkCancellation()
                let entry = autoreleasepool {
                    let version = item.file.flatMap { LibraryImages.Version(path: $0) }
                    if let i = existing[item.id], previous[i].source == item, previous[i].version == version,
                       item.file == nil || previous[i].appearance != nil {
                        return previous[i]
                    }
                    var appearance: ImageAppearance?
                    if item.kind == "image", fd >= 0, let path = item.file {
                        let name = URL(fileURLWithPath: path).lastPathComponent
                        appearance = try? ImageComparisonFeature.managed(id: item.id, name: name, directory: fd,
                                            cache: cache, mode: .composition, fallback: visual).appearance
                    }
                    return Self(item, appearance: appearance, version: version)
                }
                entries.append(entry)
                if previous.isEmpty && entries.count == 24 && page.count > 48 {
                    await preview(entries)
                }
                if lastReport.duration(to: .now) >= .milliseconds(160) {
                    await progress(entries.count)
                    lastReport = .now
                }
            }
            if page.count < 512 { break }
            args["before"] = last.seq
        }
        return entries
    }
}

struct GraphFilter: Equatable {
    enum Kind: String, CaseIterable {
        case all = "All", images = "Images", text = "Text", links = "Links", other = "Other"

        static func classify(_ kind: String) -> Kind {
            switch kind {
            case "image": .images
            case "note", "text", "quote", "code", "markdown", "pdf": .text
            case "link", "url", "web", "article", "social", "product": .links
            default: .other
            }
        }
    }
    var kind = Kind.all
    var query = ""
    var traits: [String] = []

    func apply(to entries: [GraphEntry]) -> [GraphEntry] {
        let terms = GraphEntry.normalized(query).split(whereSeparator: \.isWhitespace).map(String.init)
        return entries.filter { entry in
            (kind == .all || kind == Kind.classify(entry.source.kind))
                && traits.allSatisfy(entry.traits.contains)
                && terms.allSatisfy { entry.searchable.contains($0) }
        }
    }
}

struct GraphTopic: Identifiable {
    let id: String
    let count: Int
    var examples: [Int]
}

struct GraphLink {
    let from, to: Int
    let strength: Double
    var overlap: Int = 0
    var reason = ""
}

struct GraphOverview {
    let entries: [GraphEntry]
    let topics: [GraphTopic]
    let links: [GraphLink]

    init(entries: [GraphEntry] = [], excluding: [String] = []) {
        self.entries = entries
        var groups: [String: [Int]] = [:]
        for (i, entry) in entries.enumerated() {
            for name in entry.traits where !excluding.contains(name) {
                groups[name, default: []].append(i)
            }
        }
        // Surface traits that distinguish a useful subset, ahead of ones common to almost everything.
        let total = entries.count
        var ordered = groups.map { name, ids in
            GraphTopic(id: name, count: ids.count, examples: [])
        }.sorted { a, b in
            let left = a.count * (total - a.count), right = b.count * (total - b.count)
            if left != right { return left > right }
            return a.count == b.count ? a.id < b.id : a.count > b.count
        }
        // Show distinct specimens, even when several traits occur on the same capture.
        var used = Set<Int>()
        for i in ordered.indices.prefix(24) {
            let group = groups[ordered[i].id] ?? []
            let images = group.filter { entries[$0].source.file != nil }
            let pool = images.isEmpty ? group : images
            let first = pool.first(where: { !used.contains($0) }) ?? pool[0]
            used.insert(first)
            ordered[i].examples = [first] + pool.filter { $0 != first }.prefix(2)
        }
        topics = ordered
        let top = Array(ordered.prefix(24))
        let index = Dictionary(uniqueKeysWithValues: top.enumerated().map { ($1.id, $0) })
        var overlaps = Array(repeating: Array(repeating: 0, count: top.count), count: top.count)
        for entry in entries {
            let present = entry.traits.compactMap { index[$0] }
            for a in present { for b in present where a < b { overlaps[a][b] += 1 } }
        }
        var edges = [GraphLink]()
        for a in top.indices {
            for b in top.indices where a < b && overlaps[a][b] > 0 {
                let shared = overlaps[a][b]
                let fraction = Double(shared) / Double(top[a].count + top[b].count - shared)
                edges.append(GraphLink(from: a, to: b, strength: fraction, overlap: shared))
            }
        }
        links = edges.sorted { lhs, rhs in
            if lhs.strength != rhs.strength { return lhs.strength > rhs.strength }
            return lhs.from == rhs.from ? lhs.to < rhs.to : lhs.from < rhs.from
        }
    }
}

// Compare a chosen capture to the whole filtered set. Only a small, visible group needs
// pairwise connections and sentence embeddings. Hovering and dragging never repeat this work.
struct GraphNeighbors {
    static let maximum = 48
    var entries = [GraphEntry]()
    var links = [GraphLink]()
    var explanations = [String: String]()
    var usedImageVectors = false

    private static func comparison(_ a: GraphEntry, _ b: GraphEntry, semantic: Double?, visualMeaning: Double? = nil) -> (Double, String)? {
        let common = a.traits.filter(b.traits.contains)
        let ratio = Double(common.count) / Double(max(1, a.traits.count + b.traits.count - common.count))
        let shared = common.prefix(2).joined(separator: " · ")
        let meaning = max(0, ((semantic ?? 0) - 0.5) * 2)
        if let left = a.appearance, let right = b.appearance {
            let delta = left.differences(from: right)
            guard delta.overall < 0.40 else { return nil }
            var distance = delta.overall * (1 - 0.18 * meaning - 0.18 * ratio)
            if let visualMeaning { distance = 0.85 * distance + 0.15 * (1 - visualMeaning) / 2 }
            guard distance < 0.235 else { return nil }
            let detail: String
            if delta.composition <= min(delta.palette, delta.texture) { detail = "Similar layout" }
            else if delta.palette < delta.texture { detail = "Similar palette" }
            else { detail = "Similar texture" }
            return (1 - distance, shared.isEmpty ? detail : detail + " · " + shared)
        }
        let enoughOverlap = a.image == b.image ? !common.isEmpty : common.count >= 2 && ratio >= 0.24
        guard enoughOverlap || (semantic ?? 0) >= 0.65 else { return nil }
        return (max(ratio, semantic ?? 0), shared.isEmpty ? "Related wording" : "Shared · " + shared)
    }

    static func make(_ all: [GraphEntry], anchor: String?, vault: URL,
                     model: EmbeddingGemmaProcess? = nil) async throws -> Self {
        var result = Self()
        let pinned = anchor.flatMap { key in all.first { $0.id == key } }
        let local = pinned.flatMap { entry in
            !entry.image && !entry.text.isEmpty ? SemanticRanker.embedding(for: entry.text) { NLEmbedding.sentenceEmbedding(for: $0) } : nil
        }
        let language = local?.0 ?? .english
        let embedding = local?.1 ?? NLEmbedding.sentenceEmbedding(for: language)
        let sentenceCache = embedding.map {
            SearchFeatureCache(vault: vault, namespace: "graph-theme-\(language.rawValue)-r\($0.revision)")
        }
        func sentence(_ item: GraphEntry) -> [Float]? {
            guard !item.text.isEmpty, let embedding, let sentenceCache else { return nil }
            return (try? SemanticRanker.vectors(for: [item.text], id: item.id,
                                                cache: sentenceCache, embedding: embedding))?.first
        }

        if let pinned {
            var shortlist = RankedSearchResults<GraphEntry>(limit: maximum - 1)
            let words = pinned.keywords
            // Find paraphrases before running the more expensive sentence model on the best candidates.
            let ranker = !pinned.image && all.count > maximum ? SemanticRanker(query: pinned.text, vault: vault) : nil
            for candidate in all where candidate.id != pinned.id {
                try Task.checkCancellation()
                if pinned.image, candidate.image {
                    if let (score, _) = comparison(pinned, candidate, semantic: nil) {
                        shortlist.insert(candidate, id: candidate.id, distance: 1 - score)
                    }
                } else {
                    let shared = candidate.traits.filter(pinned.traits.contains).count
                    let common = words.isEmpty ? 0 : candidate.keywords.intersection(words).count
                    let score = Double(shared) / Double(max(1, pinned.traits.count + candidate.traits.count - shared))
                    let overlap = Double(common) / Double(max(1, words.count))
                    let meaning = candidate.image ? 0 : ranker?.wordSimilarity(candidate.keywords) ?? 0
                    let affinity = max(score, 0.75 * overlap, 0.90 * meaning)
                    if affinity > 0 || !candidate.image && !pinned.image {
                        shortlist.insert(candidate, id: candidate.id, distance: 1 - affinity)
                    }
                }
            }
            result.entries = [pinned] + shortlist.values.prefix(pinned.image ? 23 : maximum - 1)
        } else {
            // Include the oldest as well as the newest items, even in a very large library.
            let n = min(all.count, maximum)
            result.entries = (0..<n).map { all[$0 * (all.count - 1) / max(1, n - 1)] }
        }
        var vectors = [String: [Float]]()
        if let pinned, pinned.appearance != nil, let model {
            let images: [StyleImage] = result.entries.compactMap { entry in
                guard entry.appearance != nil, let path = entry.source.file else { return nil }
                return StyleImage(id: entry.id, name: URL(fileURLWithPath: path).lastPathComponent,
                                  tags: nil, note: nil, description: nil, preference: nil)
            }
            if images.count > 1 {
                vectors = try await VaultImageSearch.shared.graphVectors(images, vault: vault, model: model)
                result.usedImageVectors = !vectors.isEmpty
            }
        }
        var sentences = [[Float]?]()
        for item in result.entries {
            try Task.checkCancellation()
            sentences.append(sentence(item))
        }
        let entries = result.entries
        var candidates = [GraphLink]()
        for i in entries.indices {
            try Task.checkCancellation()
            for j in entries.indices where i < j {
                let affinity = sentences[i].flatMap { a in sentences[j].flatMap { SemanticRanker.cosine(a, $0) } }
                let imageAffinity = vectors[entries[i].id].flatMap { a in
                    vectors[entries[j].id].flatMap { SemanticRanker.cosine(a, $0) }
                }
                if let (score, reason) = comparison(entries[i], entries[j], semantic: affinity, visualMeaning: imageAffinity) {
                    candidates.append(GraphLink(from: i, to: j, strength: score, reason: reason))
                    if i == 0, pinned != nil { result.explanations[entries[j].id] = reason }
                }
            }
        }
        candidates.sort {
            if $0.strength != $1.strength { return $0.strength > $1.strength }
            return $0.from == $1.from ? $0.to < $1.to : $0.from < $1.from
        }
        if pinned != nil {
            // Stop before the weaker tail when the closest references form a distinct group.
            let outgoing = candidates.filter { $0.from == 0 }
            let cutoff = max(0, (outgoing.first?.strength ?? 0) - 0.11)
            var order = [0]
            var previous = 0.0
            var weakest: Double?
            for link in outgoing.prefix(18) where link.strength >= cutoff {
                // A new colorway can look different but still belong to the same series.
                // Look for a drop in both visual and embedding similarity when available.
                let affinity = vectors[entries[0].id].flatMap { anchor in
                    vectors[entries[link.to].id].flatMap { SemanticRanker.cosine(anchor, $0) }
                }
                let gap = previous - link.strength
                let change = affinity.flatMap { value in weakest.map { max(0, $0 - value) } }
                if pinned?.image == true, order.count > 3, gap > 0.012,
                   (gap + (change ?? gap)) / 2 > max(0.035, (1 - previous) * 0.40) { break }
                if let affinity { weakest = min(weakest ?? affinity, affinity) }
                order.append(link.to)
                previous = link.strength
            }
            let included = Set(order.map { entries[$0].id })
            result.explanations = result.explanations.filter { included.contains($0.key) }
            let positions = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
            result.entries = order.map { entries[$0] }
            candidates = candidates.compactMap { edge in
                guard let i = positions[edge.from], let j = positions[edge.to] else { return nil }
                return GraphLink(from: i, to: j, strength: edge.strength, reason: edge.reason)
            }
        }
        result.links = candidates
        return result
    }
}

extension GraphLink {
    // Avoid a web of crossing lines. Each visible node can contribute its strongest links.
    static func strongest(_ edges: [Self], count: Int) -> [Self] {
        var degrees = Array(repeating: 0, count: count)
        var links = [Self]()
        for edge in edges where edge.from < count && edge.to < count {
            let left = degrees[edge.from], right = degrees[edge.to]
            guard (left < 2 && right < 4) || (right < 2 && left < 4) else { continue }
            degrees[edge.from] += 1
            degrees[edge.to] += 1
            links.append(edge)
        }
        return links
    }
}
