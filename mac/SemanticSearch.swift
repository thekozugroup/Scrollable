import NaturalLanguage
import SwiftUI

struct SemanticSearchView: View {
    @ObservedObject var model: LibraryModel
    @State private var query = ""
    @State private var response: SemanticTextSearch.Response?
    @State private var searching = false
    @State private var error: String?
    @State private var selected: Capture?
    @State private var opening: String?
    @State private var openTask: Task<Void, Never>?

    private struct Request: Equatable {
        let query: String
        let vault: URL
    }

    var body: some View {
        let request = Request(query: query.trimmingCharacters(in: .whitespacesAndNewlines), vault: model.vault)
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search by meaning", text: $query)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search by meaning")
            if searching {
                ProgressView("Searching the library…").controlSize(.small)
            }
            if let notice = response?.notice {
                Text(notice).font(.callout).foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.red) }
            if let response, response.results.isEmpty {
                Text("No matches found.").foregroundStyle(.secondary)
            }
            if let response, !response.results.isEmpty {
                List(response.results) { hit in
                    Button {
                        open(hit, vault: request.vault)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hit.title).font(.headline)
                            Text(hit.snippet).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(opening != nil)
                }
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(minWidth: 420, minHeight: 320)
        .task(id: request) { await search(request) }
        .onDisappear { openTask?.cancel() }
        .sheet(item: $selected) { item in
            VStack(alignment: .trailing) {
                Button("Done") { selected = nil }.keyboardShortcut(.cancelAction)
                CaptureReader(item: item).environmentObject(model)
            }
            .padding()
            .frame(minWidth: 620, minHeight: 420)
        }
    }

    private func search(_ request: Request) async {
        openTask?.cancel()
        opening = nil
        selected = nil
        response = nil
        error = nil
        searching = !request.query.isEmpty
        guard searching else { return }
        do {
            try await Task.sleep(for: .milliseconds(220))
            let result = try await SemanticTextSearch.shared.search(query: request.query, vault: request.vault)
            try Task.checkCancellation()
            response = result
            searching = false
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            self.error = "Search failed. \(error.localizedDescription)"
            searching = false
        }
    }

    private func open(_ hit: SemanticTextSearch.Hit, vault: URL) {
        opening = hit.id
        openTask = Task {
            do {
                let data = try await VaultRPC.call("read", ["id": hit.id], vault: vault)
                try Task.checkCancellation()
                guard vault == model.vault else { return }
                selected = try JSONDecoder().decode(Capture.self, from: data)
                opening = nil
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.error = "Could not open result. \(error.localizedDescription)"
                opening = nil
            }
        }
    }
}

actor SemanticTextSearch {
    static let shared = SemanticTextSearch()

    struct Hit: Identifiable, Sendable {
        let id: String
        let title: String
        let snippet: String

        init(_ capture: Capture) {
            id = capture.id
            title = capture.title
            snippet = String(capture.body.prefix(240))
        }
    }

    struct Response: Sendable {
        let results: [Hit]
        let notice: String?
    }

    private let cacheRoot: URL
    private let embeddingForLanguage: (NLLanguage) -> NLEmbedding?

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures"),
         embeddingForLanguage: @escaping (NLLanguage) -> NLEmbedding? = { NLEmbedding.sentenceEmbedding(for: $0) }) {
        self.cacheRoot = cacheRoot
        self.embeddingForLanguage = embeddingForLanguage
    }

    func search(query: String, vault: URL) async throws -> Response {
        try Task.checkCancellation()
        let sample = String(query.prefix(512))
        let language = NLLanguageRecognizer.dominantLanguage(for: sample) ?? .english
        guard let embedding = embeddingForLanguage(language), let needle = Self.vector(sample, using: embedding) else {
            let matches = try await LocalSearchPages.page(vault: vault, offset: 0, filters: ["query": query])
            return Response(results: matches.map(Hit.init),
                            notice: "A local sentence embedding is unavailable for this query. Showing keyword results.")
        }

        let namespace = "text-v1-\(language.rawValue)-r\(embedding.revision)"
        let cache = SearchFeatureCache(vault: vault, namespace: namespace, root: cacheRoot)
        var ranked = RankedSearchResults<Hit>(limit: 24)
        var offset = 0
        while true {
            let page = try await LocalSearchPages.page(vault: vault, offset: offset)
            for capture in page {
                try Task.checkCancellation()
                let passages = Self.passages(for: capture)
                guard !passages.isEmpty else { continue }
                let fingerprint = SearchFeatureCache.digest(passages.joined(separator: "\u{0}"))
                let vectors: [[Float]]
                if let data = cache.read(id: capture.id, fingerprint: fingerprint),
                   let saved = try? PropertyListDecoder().decode([[Float]].self, from: data) {
                    vectors = saved
                } else {
                    var generated: [[Float]] = []
                    for passage in passages {
                        try Task.checkCancellation()
                        if let vector = Self.vector(passage, using: embedding) { generated.append(vector) }
                    }
                    vectors = generated
                    let encoder = PropertyListEncoder()
                    encoder.outputFormat = .binary
                    if let data = try? encoder.encode(vectors) {
                        cache.write(data, id: capture.id, fingerprint: fingerprint)
                    }
                }
                if let score = vectors.compactMap({ Self.cosine(needle, $0) }).max() {
                    ranked.insert(Hit(capture), id: capture.id, distance: 1 - score)
                }
            }
            guard page.count == LocalSearchPages.pageSize else { break }
            offset += page.count
        }
        try Task.checkCancellation()
        if ranked.values.isEmpty {
            let matches = try await LocalSearchPages.page(vault: vault, offset: 0, filters: ["query": query])
            return Response(results: matches.map(Hit.init), notice: "No usable local embeddings were found in this library. Showing keyword results.")
        }
        return Response(results: ranked.values, notice: nil)
    }

    private static func passages(for capture: Capture) -> [String] {
        // shortcut: Embed the title and up to eight opening passages, revisit with full-document indexing.
        let title = String(capture.title.prefix(480)).trimmingCharacters(in: .whitespacesAndNewlines)
        let body = String(capture.body.prefix(3_840))
        var passages = title.isEmpty ? [] : [title]
        var start = body.startIndex
        for _ in 0..<8 where start < body.endIndex {
            let limit = body.index(start, offsetBy: 480, limitedBy: body.endIndex) ?? body.endIndex
            let lastSpace = body[start..<limit].lastIndex(where: \.isWhitespace)
            let end = limit < body.endIndex && lastSpace.map({ body.distance(from: start, to: $0) > 240 }) == true
                ? lastSpace ?? limit : limit
            let passage = body[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            if !passage.isEmpty { passages.append(passage) }
            start = end
        }
        return passages
    }

    private static func vector(_ text: String, using embedding: NLEmbedding) -> [Float]? {
        guard let vector = embedding.vector(for: text), !vector.isEmpty else { return nil }
        let magnitude = sqrt(vector.reduce(0) { $0 + $1 * $1 })
        guard magnitude > 0, magnitude.isFinite else { return nil }
        return vector.map { Float($0 / magnitude) }
    }

    private static func cosine(_ lhs: [Float], _ rhs: [Float]) -> Double? {
        guard lhs.count == rhs.count else { return nil }
        let dot = zip(lhs, rhs).reduce(0.0) { $0 + Double($1.0) * Double($1.1) }
        return dot.isFinite ? min(1, max(-1, dot)) : nil
    }
}
