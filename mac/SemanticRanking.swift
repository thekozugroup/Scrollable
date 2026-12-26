import Accelerate
import Foundation
import NaturalLanguage

enum MeaningThreshold {
    static let range = 0.50...0.95
    static let standard = 0.75
    static let increment = 0.01
    static let preference = "search.meaningThreshold"

    static func normalized(_ value: Double) -> Double {
        guard value.isFinite else { return standard }
        let rounded = (value * 100).rounded() / 100
        return min(range.upperBound, max(range.lowerBound, rounded))
    }
}

struct SemanticDocument: Decodable {
    let id: String
    let title: String
    let body: String
    let user_note: String?
    let description: String?
    let image_file: String?
    let article: String?
    let body_passages: [String]?
    let user_note_passages: [String]?
    let article_passages: [String]?
    let pdf_passages: [String]?
    let preference: String?
    let created_at: Int?
    let tags: [String]
    let spaces: [String]

    init(id: String, title: String, body: String, user_note: String? = nil, description: String? = nil,
         article: String? = nil, article_passages: [String]? = nil,
         pdf_passages: [String]? = nil,
         preference: String? = nil, created_at: Int? = nil,
         tags: [String], spaces: [String]) {
        self.id = id
        self.title = title
        self.body = body
        self.user_note = user_note
        self.description = description
        image_file = nil
        self.article = article
        body_passages = nil
        user_note_passages = nil
        self.article_passages = article_passages
        self.pdf_passages = pdf_passages
        self.preference = preference
        self.created_at = created_at
        self.tags = tags
        self.spaces = spaces
    }
}

// Keep the full sentence scan for small result sets. Use a bounded word-vector shortlist for large ones.
struct SemanticCandidates<Value> {
    private var entries = RankedSearchResults<(SemanticDocument, Value)>(limit: 256)

    mutating func add(_ document: SemanticDocument, value: Value, using ranker: SemanticRanker) {
        if let score = ranker.shortlistScore(document) {
            entries.insert((document, value), id: document.id, distance: 1 - score)
        }
    }

    var values: [(SemanticDocument, Value)] { entries.values }
}

// Apple embedding instances are used serially by the calling actor or helper process.
final class SemanticRanker {
    private let embedding: NLEmbedding
    private let needle: [Float]
    private let cache: SearchFeatureCache
    private let wordModel: NLEmbedding?
    private let queryWords: [String]
    private let word: String?
    private let minimumScore: Double
    private var termScores: [String: Double] = [:]
    private let queryCentroid: [Float]?
    private var wordVectors: [String: [Float]] = [:]
    private let imageDirectory: Int32
    private let themeCache: SearchFeatureCache
    private let appearanceCache: SearchFeatureCache
    private var imageLabels: [String: [String]] = [:]

    var canShortlist: Bool { word == nil && queryCentroid != nil }

    init?(query: String, vault: URL,
          cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures"),
          threshold: Double = MeaningThreshold.standard,
          embeddingForLanguage: (NLLanguage) -> NLEmbedding? = { NLEmbedding.sentenceEmbedding(for: $0) }) {
        let sample = String(query.prefix(512))
        guard let (language, embedding) = Self.embedding(for: sample, embeddingForLanguage: embeddingForLanguage),
              let needle = Self.vector(sample, using: embedding) else { return nil }
        self.embedding = embedding
        self.needle = needle
        // The default anchors the existing Apple word and sentence cutoffs.
        minimumScore = MeaningThreshold.normalized(threshold) - MeaningThreshold.standard
        cache = SearchFeatureCache(vault: vault, namespace: "text-v2-\(language.rawValue)-r\(embedding.revision)", root: cacheRoot)
        themeCache = VisualFeaturePrint.themeCache(vault: vault, root: cacheRoot)
        appearanceCache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(ImageSimilarityMode.composition.cacheSuffix)", root: cacheRoot)
        imageDirectory = open(vault.resolvingSymlinksInPath().appendingPathComponent("files", isDirectory: true).path,
                              O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        let tokens = Self.words(sample)
        let wordModel = NLEmbedding.wordEmbedding(for: language)
        self.wordModel = wordModel
        queryWords = Array(Set(tokens.filter { wordModel?.contains($0) == true })).sorted()
        word = tokens.count == 1 ? tokens.first.flatMap { wordModel?.contains($0) == true ? $0 : nil } : nil
        queryCentroid = wordModel.flatMap { model in
            Self.centroid(tokens.compactMap { Self.vector($0, using: model) })
        }
    }

    deinit { if imageDirectory >= 0 { close(imageDirectory) } }

    private func passages(for document: SemanticDocument) -> [String] {
        var passages = Self.passages(for: document)
        guard let name = document.image_file, imageDirectory >= 0, !Task.isCancelled else { return passages }
        let labels: [String]
        if let known = imageLabels[document.id] {
            labels = known
        } else {
            let subjects = (try? VisualFeaturePrint.themes(id: document.id, name: name, directory: imageDirectory, cache: themeCache)) ?? []
            let style = try? ImageComparisonFeature.managed(id: document.id, name: name, directory: imageDirectory,
                                                           cache: appearanceCache, mode: .composition).appearance.labels
            labels = (style ?? []) + subjects
            if imageLabels.count < 2_048 { imageLabels[document.id] = labels }
        }
        // Classifier labels are short and can be noisy. Favor labels supported by the query.
        let tokens = Set(queryWords)
        let relevantLabels = tokens.count > 1 ? labels.filter { !tokens.isDisjoint(with: Self.words($0)) } : labels
        passages.append(contentsOf: relevantLabels)
        if relevantLabels.count > 1 { passages.append(relevantLabels.joined(separator: ", ")) }
        return passages
    }

    func includes(_ score: Double) -> Bool {
        score > minimumScore
    }

    func score(_ document: SemanticDocument) throws -> Double? {
        let passages = passages(for: document)
        guard !passages.isEmpty else { return nil }
        if let word, let wordModel {
            let terms = Set(passages.flatMap(Self.words))
            let score = terms.compactMap { term -> Double? in
                if let saved = termScores[term] { return saved.isFinite ? saved : nil }
                let score = wordModel.contains(term)
                    ? 1 - wordModel.distance(between: word, and: term, distanceType: .cosine)
                    : -Double.infinity
                if termScores.count < 8_192 { termScores[term] = score }
                return score.isFinite ? score : nil
            }.max()
            // shortcut: Fixed Apple word cutoff, revisit when embeddings can be calibrated on a broader corpus.
            return score.map { $0 - 0.1 }
        }
        let vectors = try Self.vectors(for: passages, id: document.id, cache: cache, embedding: embedding)
        guard let score = vectors.compactMap({ Self.cosine(needle, $0) }).max() else { return nil }
        // shortcut: Use supporting words for borderline sentence scores until relevance is calibrated across languages.
        if score > 0.4, score <= 0.5, let wordModel {
            let terms = Set(passages.flatMap(Self.words).filter { wordModel.contains($0) })
            if queryWords.contains(where: { queryWord in
                terms.contains { term in
                    1 - wordModel.distance(between: queryWord, and: term, distanceType: .cosine) >= 0.1
                }
            }) { return score - 0.4 }
        }
        // Keep a common zero for excluded results and preserve the raw order of matches.
        return score > 0.5 ? score - 0.4 : min(0, score - 0.5)
    }

    func wordSimilarity(_ tokens: Set<String>) -> Double? {
        guard let wordModel, let queryCentroid else { return nil }
        let vectors = tokens.sorted().compactMap { token -> [Float]? in
            if let saved = wordVectors[token] { return saved.isEmpty ? nil : saved }
            let generated = Self.vector(token, using: wordModel)
            if wordVectors.count < 4_096 { wordVectors[token] = generated ?? [] }
            return generated
        }
        guard let vector = Self.centroid(vectors), vector.count == queryCentroid.count else { return nil }
        return Double(min(1, max(-1, vDSP.dot(queryCentroid, vector))))
    }

    func shortlistScore(_ document: SemanticDocument) -> Double? {
        guard wordModel != nil, queryCentroid != nil else { return nil }
        let passages = passages(for: document)
        let combined = wordSimilarity(Set(passages.flatMap(Self.words)))
        guard document.user_note != nil || document.body_passages != nil ||
                document.pdf_passages != nil || document.article_passages != nil || document.image_file != nil else {
            return combined
        }
        // A relevant passage can disappear in the centroid of unrelated text.
        return passages.compactMap { wordSimilarity(Set(Self.words($0))) }.max().map {
            max($0, combined ?? $0)
        } ?? combined
    }

    private static func centroid(_ vectors: [[Float]]) -> [Float]? {
        guard let first = vectors.first else { return nil }
        var sum = first
        for vector in vectors.dropFirst() where vector.count == sum.count {
            vDSP.add(sum, vector, result: &sum)
        }
        let norm = sqrt(vDSP.sumOfSquares(sum))
        guard norm > 0, norm.isFinite else { return nil }
        return vDSP.divide(sum, norm)
    }

    static func embedding(for sample: String, embeddingForLanguage: (NLLanguage) -> NLEmbedding?) -> (NLLanguage, NLEmbedding)? {
        let detected = NLLanguageRecognizer.dominantLanguage(for: sample)
        if let detected, let model = embeddingForLanguage(detected) { return (detected, model) }

        // Short queries are ambiguous. Use English only when its installed vocabulary covers every word.
        let terms = Self.words(sample)
        guard (1...4).contains(terms.count),
              let vocabulary = NLEmbedding.wordEmbedding(for: .english),
              terms.allSatisfy({ vocabulary.contains($0) }),
              let model = embeddingForLanguage(.english) else { return nil }
        return (.english, model)
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    static func vectors(for passages: [String], id: String, cache: SearchFeatureCache,
                                embedding: NLEmbedding) throws -> [[Float]] {
        let fingerprint = SearchFeatureCache.digest(passages.joined(separator: "\u{0}"))
        if let data = cache.read(id: id, fingerprint: fingerprint),
           let saved = cache.vectors(from: data, id: id, fingerprint: fingerprint,
                                     dimension: embedding.dimension, maxRows: passages.count, legacy: {
               try? PropertyListDecoder().decode([[Float]].self, from: $0)
           }) {
            return saved
        }
        var vectors: [[Float]] = []
        for passage in passages {
            try Task.checkCancellation()
            if let vector = Self.vector(passage, using: embedding) { vectors.append(vector) }
        }
        cache.writeVectors(vectors, id: id, fingerprint: fingerprint)
        return vectors
    }

    private static func passages(for capture: SemanticDocument) -> [String] {
        // shortcut: Embed the title and up to eight opening passages per field, revisit with full-document indexing.
        let title = String(capture.title.prefix(480)).trimmingCharacters(in: .whitespacesAndNewlines)
        var passages = title.isEmpty ? [] : [title]
        let descriptors = (capture.tags + capture.spaces).joined(separator: ", ")
        if !descriptors.isEmpty { passages.append(String(descriptors.prefix(480))) }
        for field in [capture.user_note ?? "", capture.description ?? "", capture.body, capture.article ?? ""] {
            let text = String(field.prefix(3_840))
            var start = text.startIndex
            for _ in 0..<8 where start < text.endIndex {
                let limit = text.index(start, offsetBy: 480, limitedBy: text.endIndex) ?? text.endIndex
                let lastSpace = text[start..<limit].lastIndex(where: \.isWhitespace)
                let end = limit < text.endIndex && lastSpace.map({ text.distance(from: start, to: $0) > 240 }) == true
                    ? lastSpace ?? limit : limit
                let passage = text[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
                if !passage.isEmpty { passages.append(passage) }
                start = end
            }
        }
        var seen = Set(passages)
        for (source, splitParagraphs) in [(capture.body_passages, true), (capture.user_note_passages, true),
                                          (capture.article_passages, false)] {
            guard let windows = source else { continue }
            for window in windows.prefix(24) {
                let text = String(window.prefix(480))
                let paragraphs = splitParagraphs ? text.components(separatedBy: "\n\n") : []
                for paragraph in [text] + paragraphs.suffix(4) {
                    let passage = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !passage.isEmpty && seen.insert(passage).inserted { passages.append(passage) }
                }
            }
        }
        if let windows = capture.pdf_passages {
            var pdfPassages: [String] = []
            for window in windows.prefix(24) {
                let text = String(window.prefix(480))
                // PDF extraction separates pages with blank lines. Keep a short page distinct from adjacent text.
                for page in text.components(separatedBy: "\n\n") {
                    let passage = page.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !passage.isEmpty && seen.insert(passage).inserted { pdfPassages.append(passage) }
                }
            }
            let limit = 96
            if pdfPassages.count <= limit {
                passages.append(contentsOf: pdfPassages)
            } else {
                for index in 0..<limit {
                    passages.append(pdfPassages[index * (pdfPassages.count - 1) / (limit - 1)])
                }
            }
        }
        return passages
    }

    private static func vector(_ text: String, using embedding: NLEmbedding) -> [Float]? {
        guard let vector = embedding.vector(for: text), !vector.isEmpty else { return nil }
        let magnitude = sqrt(vector.reduce(0) { $0 + $1 * $1 })
        guard magnitude > 0, magnitude.isFinite else { return nil }
        return vector.map { Float($0 / magnitude) }
    }

    static func cosine(_ lhs: [Float], _ rhs: [Float]) -> Double? {
        guard lhs.count == rhs.count else { return nil }
        let dot = zip(lhs, rhs).reduce(0.0) { $0 + Double($1.0) * Double($1.1) }
        return dot.isFinite ? min(1, max(-1, dot)) : nil
    }
}
