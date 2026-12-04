import Foundation
import NaturalLanguage

@main
enum SemanticNativeFixtures {
    private struct Corpus: Decodable {
        struct Note: Decodable { let title: String; let body: String }
        struct Query: Decodable { let kind: String; let query: String; let related_title: String? }
        let notes: [Note]
        let queries: [Query]
    }

    static func main() async throws {
        let corpus = try JSONDecoder().decode(Corpus.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let scratch = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let vault = scratch.appendingPathComponent("Vault", isDirectory: true)
        let cache = scratch.appendingPathComponent("Cache", isDirectory: true)
        let native = SemanticTextSearch(cacheRoot: cache)
        let fallback = SemanticTextSearch(cacheRoot: cache, embeddingForLanguage: { _ in nil })
        var ids: [String: String] = [:]
        for note in corpus.notes {
            let fields: [String: Any] = ["title":note.title, "body":note.body, "kind":"note",
                                        "preference": note.title == "Harbor crossing" ? "like" : "neutral"]
            let data = try await VaultRPC.call("save", fields, vault: vault)
            ids[note.title] = try JSONDecoder().decode(Capture.self, from: data).id
        }

        let english = NLEmbedding.sentenceEmbedding(for: .english)
        let vocabulary = NLEmbedding.wordEmbedding(for: .english)
        print("Apple English sentence: \(english?.dimension ?? 0) dimensions, revision \(english?.revision ?? 0); word: \(vocabulary?.dimension ?? 0) dimensions")
        for query in corpus.queries {
            let keyword = try await fallback.search(query: query.query, vault: vault)
            precondition(keyword.notice?.contains("Showing keyword results") == true)
            precondition(keyword.results.map(\.title) == (query.kind == "direct" ? [query.related_title!] : []))
            let meaning = try await native.search(query: query.query, vault: vault)
            print("\(query.query): words=\(keyword.results.map(\.title)) meaning=\(meaning.results.map(\.title)) notice=\(meaning.notice ?? "none")")
            if english != nil && vocabulary != nil {
                precondition(meaning.notice == nil)
                if let expected = query.related_title { precondition(meaning.results.first?.title == expected) }
                else { precondition(meaning.results.isEmpty) }
            }
        }
        let articleURL = "https://example.invalid/"
        let linkData = try await VaultRPC.call("save", [
            "title": "Cached link", "kind": "link", "url": articleURL, "preference": "like",
            "body": "Personal note stays separate",
            "reader_article": ["source_url": articleURL, "final_url": articleURL, "text": "A penguin walks on the ice."]
        ], vault: vault)
        let link = try JSONDecoder().decode(Capture.self, from: linkData)
        let articleHit = try await native.search(query: "penguin", vault: vault, preference: "like")
        if english != nil && vocabulary != nil { precondition(articleHit.notice == nil) }
        precondition(articleHit.results.first?.id == link.id)
        precondition(articleHit.results.first?.snippet == "Personal note stays separate")
        _ = try await VaultRPC.call("update", ["id": link.id, "trashed": true], vault: vault)

        let disabled = try await native.search(query: "ocean", vault: vault, meaning: false)
        precondition(disabled.notice?.contains("Search by meaning is off") == true)
        precondition(disabled.results.contains { $0.title == "Harbor crossing" })
        let noPreferenceMatch = try await fallback.search(query: "ocean", vault: vault, preference: "dislike")
        precondition(noPreferenceMatch.results.isEmpty && noPreferenceMatch.notice != nil)
        let updated = try await VaultRPC.call("update", ["id":ids["Careful repair"]!, "preference":"dislike"], vault: vault)
        let updatedCapture = try JSONDecoder().decode(Capture.self, from: updated)
        precondition(updatedCapture.preference == "dislike")
        let disliked = try await native.search(query: "bicycle", vault: vault, preference: "dislike")
        precondition(disliked.results.map(\.preference) == ["dislike"])
        let handoff = try await AgentSelection(vault: vault).handoff(disliked.results.map(\.id))
        let handoffID = URL(string: handoff)!.lastPathComponent
        let received = try await VaultRPC.call("read_handoff", ["id":handoffID], vault: vault)
        let payload = try JSONSerialization.jsonObject(with: received) as! [String: Any]
        let items = payload["items"] as! [[String: Any]]
        precondition(items.first?["id"] as? String == ids["Careful repair"])

        let phrase = "A mechanic repairs a bike whose chain is broken"
        let first = try await native.search(query: phrase, vault: vault)
        let second = try await SemanticTextSearch(cacheRoot: cache).search(query: phrase, vault: vault)
        precondition(first.results.map(\.id) == second.results.map(\.id))
        if english != nil {
            precondition(first.notice == nil && first.results.first?.title == "Careful repair")
        }
        if let cached = SemanticRanker(query: phrase, vault: vault, cacheRoot: cache),
           let clean = SemanticRanker(query: phrase, vault: vault, cacheRoot: scratch.appendingPathComponent("Fresh Cache")),
           let isolated = SemanticRanker(query: phrase, vault: scratch.appendingPathComponent("Other Vault"), cacheRoot: cache) {
            let before = SemanticDocument(id: "shared-id", title: "Fixture", body: phrase, tags: [], spaces: [])
            let after = SemanticDocument(id: before.id, title: "Fixture", body: "A volcano erupts at dawn.", tags: [], spaces: [])
            let original = try cached.score(before)
            let edited = try cached.score(after)
            let fresh = try clean.score(after)
            let other = try isolated.score(after)
            precondition(original != edited && edited == fresh && fresh == other)
        }
        print("Semantic corpus, keyword fallback, preference refresh, and MCP handoff passed.")
    }
}
