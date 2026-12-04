import Darwin
import Foundation

@main
enum MeaningMain {
    private struct Request: Decodable {
        let query: String
        let vault: String
        let capacity: Int
        let count: UInt64?
    }

    private struct Response: Encodable {
        let ids: [String]
        let total: Int
        let available: Bool
        let shortlisted: Bool
    }

    static func main() throws {
        let parent = ProcessInfo.processInfo.environment["SCROLLABLE_MEANING_PARENT"].flatMap(Int32.init)
        func checkParent() throws {
            if let parent, getppid() != parent { throw CancellationError() }
        }
        try checkParent()
        guard let line = readLine() else { throw CocoaError(.fileReadCorruptFile) }
        let decoder = JSONDecoder()
        let request = try decoder.decode(Request.self, from: Data(line.utf8))
        guard (1...200).contains(request.capacity) else { throw CocoaError(.fileReadCorruptFile) }
        let vault = URL(fileURLWithPath: request.vault, isDirectory: true)
        let ranker = SemanticRanker(query: request.query, vault: vault)
        var ranked = RankedSearchResults<String>(limit: request.capacity)
        var total = 0
        var hasFeatures = false
        // shortcut: Rerank at most 256 coarse candidates for large sentence searches.
        let shortlist = (request.count ?? 0) > 512 && ranker?.canShortlist == true
        var candidates = SemanticCandidates<Void>()
        func add(_ document: SemanticDocument, score: Double) {
            hasFeatures = true
            if score > 0 {
                total += 1
                ranked.insert(document.id, id: document.id, distance: 1 - score)
            }
        }
        while let line = readLine() {
            try checkParent()
            guard let ranker else { continue }
            let document = try decoder.decode(SemanticDocument.self, from: Data(line.utf8))
            if shortlist {
                candidates.add(document, value: (), using: ranker)
            } else if let score = try ranker.score(document) {
                add(document, score: score)
            }
        }
        if let ranker, shortlist {
            for (document, _) in candidates.values {
                try checkParent()
                if let score = try ranker.score(document) { add(document, score: score) }
            }
        }
        let result = Response(ids: ranked.values, total: total, available: hasFeatures, shortlisted: shortlist)
        FileHandle.standardOutput.write(try JSONEncoder().encode(result))
    }
}
