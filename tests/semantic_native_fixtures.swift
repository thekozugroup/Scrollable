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

    private struct ReferenceCorpus: Decodable {
        struct Note: Decodable { let title: String?; let body: String; let sha256: String }
        struct Query: Decodable {
            let query: String
            let expected_scrollable: [String]
            let reference_count: Int
        }
        let notes: [Note]
        let queries: [Query]
    }

    static func main() async throws {
        let corpusURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let corpus = try JSONDecoder().decode(Corpus.self, from: Data(contentsOf: corpusURL))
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
                let expected = query.query == "sea" ? [] : [query.related_title].compactMap { $0 }
                precondition(meaning.results.map(\.title) == expected)
            }
        }
        if english != nil && vocabulary != nil {
            for (label, expectedDifferences) in [("complete", []), ("native", ["bike"])] {
                let referenceURL = corpusURL.deletingLastPathComponent()
                    .appendingPathComponent("semantic-corpus-build144-\(label).json")
                let reference = try JSONDecoder().decode(ReferenceCorpus.self, from: Data(contentsOf: referenceURL))
                let documents = reference.notes.map { note in
                    precondition(SearchFeatureCache.digest(note.body) == note.sha256)
                    return SemanticDocument(id: note.sha256, title: note.title ?? "", body: note.body, tags: [], spaces: [])
                }
                var differences: [String] = []
                for query in reference.queries {
                    guard let ranker = SemanticRanker(query: query.query, vault: vault, cacheRoot: cache) else {
                        preconditionFailure("No embedding for \(query.query)")
                    }
                    var ranked = RankedSearchResults<String>(limit: documents.count)
                    for document in documents {
                        if let score = try ranker.score(document), ranker.includes(score) {
                            let title = String(document.body.prefix(while: { !$0.isNewline }))
                            ranked.insert(title, id: document.id, distance: 1 - score)
                        }
                    }
                    precondition(ranked.values == query.expected_scrollable,
                                 "Unexpected \(label) results for \(query.query): \(ranked.values)")
                    if ranked.values.count != query.reference_count { differences.append(query.query) }
                }
                precondition(differences == expectedDifferences, "Unexpected \(label) differences: \(differences)")
                print("Build 144 \(label) corpus: \(reference.queries.count - differences.count)/\(reference.queries.count) reference result counts match.")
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
        let excluded = try await native.search(query: "ocean", vault: vault, excluding: ids["Harbor crossing"])
        precondition(!excluded.results.contains { $0.id == ids["Harbor crossing"] })
        let excludedFallback = try await fallback.search(query: "ocean", vault: vault, excluding: ids["Harbor crossing"])
        precondition(excludedFallback.results.isEmpty)
        let noPreferenceMatch = try await fallback.search(query: "ocean", vault: vault, preference: "dislike")
        precondition(noPreferenceMatch.results.isEmpty && noPreferenceMatch.notice != nil)
        let updated = try await VaultRPC.call("update", ["id":ids["Careful repair"]!, "preference":"dislike"], vault: vault)
        let updatedCapture = try JSONDecoder().decode(Capture.self, from: updated)
        precondition(updatedCapture.preference == "dislike")
        let disliked = try await native.search(query: "bicycle", vault: vault, preference: "dislike")
        precondition(disliked.results.map(\.preference) == ["dislike"])
        precondition(disliked.results.map(\.id) == [ids["Careful repair"]!])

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

        if english != nil && vocabulary != nil {
            let rationale = String(repeating: "The cook prepares tomatoes and basil for supper. ", count: 100)
            precondition(rationale.count > 3_840)
            func document(_ id: String, body: String, note: String?) throws -> SemanticDocument {
                let fields: [String: Any] = ["id": id, "title": "Kitchen notebook", "body": body,
                                             "user_note": note as Any? ?? NSNull(), "tags": [], "spaces": []]
                return try JSONDecoder().decode(SemanticDocument.self, from: JSONSerialization.data(withJSONObject: fields))
            }
            let source = try document("source", body: "A mechanic fixes a bicycle with a broken chain.", note: rationale)
            let note = try document("note", body: rationale, note: "A mechanic fixes a bicycle with a broken chain. " + rationale)
            let control = try document("control", body: rationale, note: nil)
            guard let ranker = SemanticRanker(query: "bike", vault: vault, cacheRoot: cache) else {
                preconditionFailure("No embedding for bike")
            }
            for document in [source, note] {
                guard let score = try ranker.score(document) else { preconditionFailure("Missing semantic score") }
                precondition(ranker.includes(score), "Bike did not match bicycle in \(document.id)")
            }
            if let score = try ranker.score(control) {
                precondition(!ranker.includes(score), "Unrelated control matched bike")
            }

            let tail = "A mechanic fixes a bicycle with a broken chain."
            let lateData = try await VaultRPC.call("save", [
                "title": "Long image rationale", "kind": "image", "body": "An ink study.",
                "user_note": rationale + "\n\n" + tail, "preference": "like"
            ], vault: vault)
            let lateImage = try JSONDecoder().decode(Capture.self, from: lateData)
            for query in ["bike", "bike repair"] {
                let result = try await native.search(query: query, vault: vault, preference: "like")
                precondition(result.results.contains { $0.id == lateImage.id }, "Missing long rationale for \(query)")
            }
        }

        let pdfQuery = "bike"
        let firstPage = String(repeating: "The cook slices ripe tomatoes and basil for supper. ", count: 80)
        let laterPage = "A mechanic fixes a bicycle with a broken chain."
        let pdfData = try await VaultRPC.call("save", [
            "title": "Kitchen notebook", "kind": "pdf", "body": firstPage
        ], vault: vault)
        let pdf = try JSONDecoder().decode(Capture.self, from: pdfData)
        let openingMeaning = try await native.search(query: pdfQuery, vault: vault)
        precondition(!openingMeaning.results.contains { $0.id == pdf.id }, "PDF opening matched \(pdfQuery)")

        // Match the page separator used by PDF extraction and put the second page beyond the opening window.
        _ = try await VaultRPC.call("update", ["id": pdf.id, "body": firstPage + "\n\n" + laterPage], vault: vault)
        let pdfWords = try await native.search(query: pdfQuery, vault: vault, meaning: false)
        precondition(!pdfWords.results.contains { $0.id == pdf.id }, "PDF matched \(pdfQuery) in words-only search")
        if english != nil && vocabulary != nil {
            let pdfMeaning = try await native.search(query: pdfQuery, vault: vault)
            precondition(openingMeaning.notice == nil && pdfMeaning.notice == nil)
            precondition(pdfMeaning.results.contains { $0.id == pdf.id }, "Later PDF text did not match \(pdfQuery)")
        }

        precondition(firstPage.count > 3_840)
        let longArticleURL = "https://example.invalid/long-article"
        let controlURL = "https://example.invalid/article-control"
        let longArticleData = try await VaultRPC.call("save", [
            "title": "Kitchen notebook", "kind": "link", "url": longArticleURL,
            "reader_article": ["source_url": longArticleURL, "final_url": longArticleURL,
                               "text": firstPage + "\n\n" + laterPage]
        ], vault: vault)
        let controlData = try await VaultRPC.call("save", [
            "title": "Kitchen notebook", "kind": "link", "url": controlURL,
            "reader_article": ["source_url": controlURL, "final_url": controlURL, "text": firstPage]
        ], vault: vault)
        let longArticle = try JSONDecoder().decode(Capture.self, from: longArticleData)
        let control = try JSONDecoder().decode(Capture.self, from: controlData)
        let articleWords = try await native.search(query: pdfQuery, vault: vault, meaning: false)
        precondition(!articleWords.results.contains { $0.id == longArticle.id || $0.id == control.id },
                     "Cached article matched \(pdfQuery) in words-only search")
        if english != nil && vocabulary != nil {
            let articleMeaning = try await native.search(query: pdfQuery, vault: vault)
            precondition(articleMeaning.notice == nil)
            precondition(articleMeaning.results.contains { $0.id == longArticle.id }, "Later article text did not match \(pdfQuery)")
            precondition(!articleMeaning.results.contains { $0.id == control.id }, "Article opening matched \(pdfQuery)")
            _ = try await VaultRPC.call("update", ["id": longArticle.id, "url": "https://example.invalid/changed"], vault: vault)
            let staleArticle = try await native.search(query: pdfQuery, vault: vault)
            precondition(!staleArticle.results.contains { $0.id == longArticle.id }, "Stale article matched \(pdfQuery)")
        }
        print("Semantic corpus, later PDF and article text, keyword fallback, preference refresh, and MCP handoff passed.")
    }
}
