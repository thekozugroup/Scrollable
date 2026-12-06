import NaturalLanguage
import SwiftUI

struct SemanticSearchView: View {
    @ObservedObject var model: LibraryModel
    @AppStorage("search.nativeMeaning") private var nativeMeaning = true
    @State private var query = ""
    @State private var response: SemanticTextSearch.Response?
    @State private var searching = false
    @State private var error: String?
    @State private var selected: Capture?
    @State private var agentSelection: AgentSelection?
    @State private var preference: String?
    @State private var opening: String?
    @State private var openTask: Task<Void, Never>?

    private struct Request: Equatable {
        let query: String
        let vault: URL
        let preference: String?
        let meaning: Bool
        let threshold: Double
    }

    var body: some View {
        let request = Request(query: query.trimmingCharacters(in: .whitespacesAndNewlines), vault: model.vault,
                              preference: preference, meaning: nativeMeaning, threshold: model.meaningThreshold)
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search by meaning", text: $query)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search by meaning")
            Picker("Preference", selection: $preference) {
                Text("All").tag(nil as String?)
                Text("Liked").tag("like" as String?)
                Text("Disliked").tag("dislike" as String?)
            }
            .pickerStyle(.segmented)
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
                Button("Send Results to Agent…", systemImage: "paperplane") {
                    agentSelection = AgentSelection(vault: request.vault, ids: response.results.map(\.id))
                }
                List(response.results) { hit in
                    Button {
                        open(hit, vault: request.vault)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(hit.title).font(.headline)
                                if hit.preference == "like" || hit.preference == "dislike" {
                                    let liked = hit.preference == "like"
                                    Label(liked ? "Liked" : "Disliked", systemImage: liked ? "hand.thumbsup" : "hand.thumbsdown")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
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
        .sheet(item: $agentSelection) { selection in
            SendToAgentSheet(selection: selection) {
                UserDefaults.standard.set("agents", forKey: "settingsPane")
                model.openSettings?()
            }
        }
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
        agentSelection = nil
        response = nil
        error = nil
        searching = !request.query.isEmpty
        guard searching else { return }
        do {
            try await Task.sleep(for: .milliseconds(220))
            let result = try await SemanticTextSearch.shared.search(query: request.query, vault: request.vault,
                                                                   preference: request.preference, meaning: request.meaning,
                                                                   threshold: request.threshold)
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
        let preference: String
        let createdAt: Int?

        init(_ document: SemanticDocument) {
            id = document.id
            title = document.title
            let text = document.user_note.map { $0 + "\n\n" + document.body } ?? document.body
            snippet = String(text.prefix(240))
            preference = document.preference ?? "neutral"
            createdAt = document.created_at
        }

        init(_ capture: Capture) {
            id = capture.id
            title = capture.title
            snippet = String(capture.body.prefix(240))
            preference = capture.preference
            createdAt = capture.created_at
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

    func search(query: String, vault: URL, preference: String? = nil, meaning: Bool = true,
                threshold: Double = MeaningThreshold.standard, excluding excludedID: String? = nil) async throws -> Response {
        try Task.checkCancellation()
        let filters: [String: Any] = preference.map { ["preference": $0] } ?? [:]
        guard meaning else {
            return try await keywords(query, vault: vault, filters: filters, excluding: excludedID, notice: "Search by meaning is off.")
        }
        guard let ranker = SemanticRanker(query: query, vault: vault, cacheRoot: cacheRoot, threshold: threshold,
                                          embeddingForLanguage: embeddingForLanguage) else {
            return try await keywords(query, vault: vault, filters: filters, excluding: excludedID,
                                      notice: "A local sentence embedding is unavailable for this query.")
        }
        let count = try await VaultRPC.call("count", filters, vault: vault)
        let shortlist = (try JSONDecoder().decode(Int.self, from: count)) > 512 && ranker.canShortlist
        var candidates = SemanticCandidates<Hit>()
        var ranked = RankedSearchResults<Hit>(limit: 24)
        var hasFeatures = false
        func add(_ document: SemanticDocument, hit: Hit) throws {
            guard let score = try ranker.score(document) else { return }
            hasFeatures = true
            if ranker.includes(score) { ranked.insert(hit, id: hit.id, distance: 1 - score) }
        }
        var offset = 0
        while true {
            var args = filters
            args["limit"] = LocalSearchPages.pageSize
            args["offset"] = offset
            args["sort"] = "oldest"
            let data = try await VaultRPC.call("semantic_documents", args, vault: vault)
            let page = try JSONDecoder().decode([SemanticDocument].self, from: data)
            for document in page where document.id != excludedID {
                try Task.checkCancellation()
                let hit = Hit(document)
                if shortlist { candidates.add(document, value: hit, using: ranker) }
                else { try add(document, hit: hit) }
            }
            guard page.count == LocalSearchPages.pageSize else { break }
            offset += page.count
        }
        for (document, hit) in candidates.values {
            try Task.checkCancellation()
            try add(document, hit: hit)
        }
        try Task.checkCancellation()
        if !hasFeatures {
            return try await keywords(query, vault: vault, filters: filters, excluding: excludedID,
                                      notice: "No usable embeddings were found for these captures.")
        }
        return Response(results: ranked.values, notice: nil)
    }

    private func keywords(_ query: String, vault: URL, filters: [String: Any], excluding excludedID: String?,
                          notice: String) async throws -> Response {
        var args = filters
        args["query"] = query
        args["sort"] = "relevance"
        let matches = try await LocalSearchPages.page(vault: vault, offset: 0, filters: args)
        return Response(results: matches.filter { $0.id != excludedID }.map(Hit.init), notice: notice + " Showing keyword results.")
    }

}
