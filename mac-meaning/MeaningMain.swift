import Darwin
import Foundation

@main
enum MeaningMain {
    private struct Request: Decodable {
        let query: String
        let vault: String
        let capacity: Int
        let count: UInt64?
        let threshold: Double?
    }

    private struct Response: Encodable {
        let ids: [String]
        let total: Int
        let available: Bool
        let shortlisted: Bool
    }

    static func main() throws {
        if CommandLine.arguments.dropFirst().first == "--similar-images" {
            try ImageRank.run()
            return
        }
        let parent = ProcessInfo.processInfo.environment["SCROLLABLE_MEANING_PARENT"].flatMap(Int32.init)
        func wasCancelled() -> Bool { parent.map { getppid() != $0 } ?? false }
        guard !wasCancelled() else { return }
        guard let line = readLine() else { throw CocoaError(.fileReadCorruptFile) }
        let decoder = JSONDecoder()
        let request = try decoder.decode(Request.self, from: Data(line.utf8))
        guard (1...200).contains(request.capacity) else { throw CocoaError(.fileReadCorruptFile) }
        let threshold = request.threshold ?? MeaningThreshold.standard
        guard MeaningThreshold.range.contains(threshold) else { throw CocoaError(.fileReadCorruptFile) }
        let vault = URL(fileURLWithPath: request.vault, isDirectory: true)
        #if SCROLLABLE_FIXTURE
        let scratch = ProcessInfo.processInfo.environment["TMPDIR"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory
        let ranker = SemanticRanker(query: request.query, vault: vault,
                                    cacheRoot: scratch.appendingPathComponent("MeaningCache"), threshold: threshold)
        #else
        let ranker = SemanticRanker(query: request.query, vault: vault, threshold: threshold)
        #endif
        var ranked = RankedSearchResults<String>(limit: request.capacity)
        var total = 0
        var hasFeatures = false
        // shortcut: Rerank at most 256 coarse candidates for large sentence searches.
        let shortlist = (request.count ?? 0) > 512 && ranker?.canShortlist == true
        var candidates = SemanticCandidates<Void>()
        func add(_ document: SemanticDocument, score: Double, using ranker: SemanticRanker) {
            hasFeatures = true
            if ranker.includes(score) {
                total += 1
                ranked.insert(document.id, id: document.id, distance: 1 - score)
            }
        }
        while let line = readLine() {
            guard !wasCancelled() else { return }
            guard let ranker else { continue }
            let document = try decoder.decode(SemanticDocument.self, from: Data(line.utf8))
            if shortlist {
                candidates.add(document, value: (), using: ranker)
            } else if let score = try ranker.score(document) {
                add(document, score: score, using: ranker)
            }
        }
        if let ranker, shortlist {
            for (document, _) in candidates.values {
                guard !wasCancelled() else { return }
                if let score = try ranker.score(document) { add(document, score: score, using: ranker) }
            }
        }
        let available = hasFeatures || (ranker != nil && request.count == 0)
        let result = Response(ids: ranked.values, total: total, available: available, shortlisted: shortlist)
        FileHandle.standardOutput.write(try JSONEncoder().encode(result))
    }
}
