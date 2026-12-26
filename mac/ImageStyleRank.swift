import Foundation
import NaturalLanguage

// Private inputs. Only numerical signals cross the helper output boundary.
struct StyleImage: Decodable, Sendable {
    let id, name: String
    let tags: [String]?
    let note, description, preference: String?
}

struct ImageMatchSignals: Encodable, Sendable {
    let palette, composition, texture: Double
    var context, preference: Double?
    var embedding: Double? = nil
    var sharedTraits: [String] = []
    var conflictingTraits: [String] = []

    private enum CodingKeys: String, CodingKey {
        case palette, composition, texture, context, preference, embedding
    }
}

struct StyleLanguage {
    let positive, avoided: Set<String>
    let focus: Set<String>
    let text: String

    private static let filler: Set<String> = [
        "a", "an", "and", "are", "as", "at", "be", "but", "by", "for", "from", "has", "i", "in", "is",
        "it", "its", "my", "of", "on", "or", "really", "that", "the", "this", "to", "use", "very", "with",
        "image", "design", "photo", "style", "layout", "screenshot", "example", "picture", "inspiration",
        "colors", "palette", "tones", "using", "feel", "look", "more", "only", "also", "do", "me", "here", "how", "what",
        "fan", "quite", "just", "any", "over", "than", "especially", "so", "something", "should", "would", "we"
    ]

    // Keep compound design terms intact. A preference for sans serif should not reward serif.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "rather than ", with: "avoid ")
            .replacingOccurrences(of: "instead of ", with: "avoid ")
            .replacingOccurrences(of: "not a fan of ", with: "avoid ")
            .replacingOccurrences(of: "sans serif", with: "sans")
            .replacingOccurrences(of: "high contrast", with: "highcontrast")
            .replacingOccurrences(of: "low contrast", with: "softcontrast")
            .replacingOccurrences(of: "soft contrast", with: "softcontrast")
            .replacingOccurrences(of: "drop shadow", with: "shadow")
            .replacingOccurrences(of: "rounded corners", with: "rounded")
            .replacingOccurrences(of: "negative space", with: "whitespace")
            .replacingOccurrences(of: "white space", with: "whitespace")
            .replacingOccurrences(of: "open space", with: "whitespace")
            .replacingOccurrences(of: "not only ", with: "")
            .split { !$0.isLetter && !$0.isNumber }.map { word in
                switch word {
                case "gradients": return "gradient"
                case "geometrical": return "geometric"
                case "monospaced", "fixedwidth": return "monospace"
                case "grainy": return "grain"
                case "minimalistic": return "minimal"
                case "muted", "desaturated": return "muted"
                case "colour", "color": return "color"
                case "greyscale", "grayscale", "monochromatic": return "monochrome"
                case "serifs": return "serif"
                case "hairlines": return "hairline"
                case "shadows": return "shadow"
                case "corners": return "corner"
                case "grids": return "grid"
                case "airiness", "airy", "spacious": return "whitespace"
                case "type", "typeface", "font", "fonts": return "typography"
                case "minimalism", "minimalist": return "minimal"
                default: return String(word)
                }
            }
    }

    init(_ image: StyleImage) {
        var wanted = [String](), unwanted = Set<String>()
        // Polarity is explicit in personal notes only. Titles, folder names and subject labels
        // are not evidence of taste. Keep the remaining words for local sentence embeddings.
        for clause in (image.note ?? "").split(whereSeparator: { ".;!?\n".contains($0) }) {
            var negative = false, negated = false, comparing = false
            for segment in clause.split(separator: ",") {
                let words = Self.words(String(segment))
                // Keep lists like "avoid gradients, shadows" together. A new phrase can change direction.
                if words.count > 1, let first = words.first, !["and", "or", "nor"].contains(first) {
                    negative = false
                    negated = false
                }
                for word in words {
                    switch word {
                    case "not", "no", "never", "dont", "isnt":
                        negative = true
                        negated = true
                        continue
                    case "avoid", "dislike", "dislikes", "hate", "without", "too", "less", "except":
                        negative = true
                    case "over" where comparing:
                        negative = true
                        comparing = false
                    case "but", "instead", "however":
                        negative = false
                        comparing = false
                    case "prefer", "love", "want", "like", "likes":
                        negative = negated
                        comparing = word == "prefer" && !negative
                    default:
                        if Self.filler.contains(word) { continue }
                        if negative { unwanted.insert(word) } else { wanted.append(word) }
                    }
                    negated = false
                }
            }
        }
        let metadata = (image.tags ?? []).joined(separator: ", ") + " " + (image.description ?? "")
        let descriptive = Self.words(metadata).filter { !Self.filler.contains($0) }
        var seen = Set<String>()
        let terms = (wanted + descriptive).filter { !unwanted.contains($0) && seen.insert($0).inserted }
        positive = seen
        focus = Set(wanted).subtracting(unwanted)
        avoided = unwanted
        text = String(terms.joined(separator: " ").prefix(480))
    }

    // A fixed design vocabulary keeps arbitrary note fragments and subject names out of labels.
    private static let designTerms = [
        "sans", "serif", "monospace", "condensed", "whitespace", "grid", "geometric", "hairline", "rounded",
        "gradient", "shadow", "grain", "highcontrast", "softcontrast", "monochrome", "muted", "vibrant",
        "minimal", "editorial", "typography", "horizontal", "vertical", "texture", "dark", "light"
    ]
    private static let names = [
        "sans": "sans serif", "highcontrast": "high contrast", "softcontrast": "soft contrast",
        "whitespace": "white space", "rounded": "rounded corners", "shadow": "shadows",
        "gradient": "gradients", "hairline": "hairlines"
    ]

    static func traitNames(_ terms: Set<String>, limit: Int = 3) -> [String] {
        return designTerms.lazy.filter(terms.contains).prefix(limit).map { names[$0] ?? $0 }
    }

    func affinity(with evidence: Set<String>) -> Double? {
        guard !evidence.isEmpty && (!positive.isEmpty || !avoided.isEmpty) else { return nil }
        func coverage(_ terms: Set<String>) -> Double {
            terms.isEmpty ? 0 : Double(terms.intersection(evidence).count) / Double(terms.count)
        }
        // A detailed caption should not dilute a short note about the user's priorities.
        let good = focus.isEmpty ? coverage(positive) : 0.75 * coverage(focus) + 0.25 * coverage(positive)
        let bad = coverage(avoided)
        return good * (1 - 0.25 * bad) - bad
    }
}

final class ImageStyleRanker {
    struct Match {
        let candidate: StyleImage
        var distance: Double
        let preferred: Bool
        var signals: ImageMatchSignals?
        let text: String
        let evidence: Set<String>
    }

    private struct Reference {
        let feature: ImageComparisonFeature
        let themes: Set<String>
        let language: StyleLanguage?
    }

    private let vault, root: URL
    private let directory: Int32
    private let mode: ImageSimilarityMode
    private let cache, themes: SearchFeatureCache
    private let references: [Reference]
    private let anchors: [StyleImage]
    private let ids: Set<String>
    private let needsThemes, needsContext: Bool
    private var ranked: RankedSearchResults<Match>
    private let limit: Int

    init(anchors: [StyleImage], vault: URL, root: URL, directory: Int32,
         mode: ImageSimilarityMode, limit: Int) throws {
        let unique = Set(anchors.map(\.id))
        guard !anchors.isEmpty, unique.count == anchors.count else { throw CocoaError(.fileReadCorruptFile) }
        self.vault = vault
        self.root = root
        self.directory = directory
        self.mode = mode
        self.limit = limit
        self.ids = unique
        self.anchors = anchors.sorted { $0.id < $1.id }
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(mode.cacheSuffix)", root: root)
        let themes = VisualFeaturePrint.themeCache(vault: vault, root: root)
        self.cache = cache
        self.themes = themes
        references = try self.anchors.map { image in
            try Task.checkCancellation()
            let feature = try ImageComparisonFeature.managed(id: image.id, name: image.name, directory: directory, cache: cache, mode: mode)
            let labels = mode == .visual ? try? VisualFeaturePrint.themes(id: image.id, name: image.name, directory: directory, cache: themes) : nil
            let language = mode == .visual ? StyleLanguage(image) : nil
            return Reference(feature: feature, themes: Set(labels ?? []), language: language)
        }
        needsThemes = references.contains { !$0.themes.isEmpty }
        needsContext = references.contains { ref in
            guard let language = ref.language else { return false }
            return !language.positive.isEmpty || !language.avoided.isEmpty
        }
        // Bound cold sentence inference independently of the requested page size.
        ranked = RankedSearchResults(limit: needsContext ? max(64, limit) : limit)
    }

    func consider(_ candidate: StyleImage) throws {
        guard !ids.contains(candidate.id),
              let feature = try? ImageComparisonFeature.managed(id: candidate.id, name: candidate.name,
                directory: directory, cache: cache, mode: mode) else { return }
        let labels = needsThemes ? try? VisualFeaturePrint.themes(id: candidate.id, name: candidate.name,
                                                                  directory: directory, cache: themes) : nil
        let subjects = Set(labels ?? [])
        let language = needsContext ? StyleLanguage(candidate) : nil
        let evidence = language?.positive.union(StyleLanguage.words(feature.appearance.labels.joined(separator: ", "))) ?? []
        var total = 0.0, palette = 0.0, composition = 0.0, texture = 0.0, context = 0.0
        for source in references {
            try Task.checkCancellation()
            let delta = mode == .visual ? source.feature.appearance.differences(from: feature.appearance) : nil
            guard let raw = try? source.feature.distance(to: feature, differences: delta) else { return }
            total += VisualFeaturePrint.contextualDistance(raw, source.themes, subjects)
            if let delta {
                palette += 1 - delta.palette
                composition += 1 - delta.composition
                texture += 1 - delta.texture
                context += source.language?.affinity(with: evidence) ?? 0
            }
        }
        let count = Double(references.count)
        let exact = references.count == 1 && references[0].feature.matchesOriginal(of: feature)
        let preference: Double? = candidate.preference == "like" ? 1 : candidate.preference == "dislike" ? -1 : nil
        let signals = mode == .visual ? ImageMatchSignals(palette: palette / count, composition: composition / count,
            texture: texture / count, context: needsContext ? context / count : nil, preference: preference) : nil
        let raw = exact ? 0 : total / count
        let match = Match(candidate: candidate, distance: raw, preferred: exact, signals: signals,
                          text: language?.text ?? "", evidence: evidence)
        ranked.insert(match, id: candidate.id, distance: Self.adjusted(match), preferred: exact)
    }

    // A like can break a close tie. A disliked trait can counter a similar palette.
    // Keep exact file matches first and never infer approval from a bookmark.
    private static func adjusted(_ match: Match) -> Double {
        guard !match.preferred, let signals = match.signals else { return match.distance }
        let context = signals.context ?? 0, preference = signals.preference ?? 0
        let bonus = 0.32 * max(0, context) + 0.06 * max(0, preference)
        let penalty = 0.14 * max(0, -context) + 0.055 * max(0, -preference)
        return min(1, match.distance * (1 - bonus) + penalty)
    }

    func results() throws -> [Match] {
        var matches = ranked.values
        guard needsContext, !matches.isEmpty else {
            return matches.map { value in
                var match = value
                match.distance = Self.adjusted(match)
                return match
            }
        }
        let sample = references.compactMap { $0.language?.text }.joined(separator: " ")
        if !sample.isEmpty, let (language, embedding) = SemanticRanker.embedding(for: String(sample.prefix(512)),
                embeddingForLanguage: { NLEmbedding.sentenceEmbedding(for: $0) }) {
            let vectors = SearchFeatureCache(vault: vault, namespace: "style-text-v1-\(language.rawValue)-r\(embedding.revision)", root: root)
            func vector(_ text: String, id: String) throws -> [Float]? {
                guard !text.isEmpty else { return nil }
                return try SemanticRanker.vectors(for: [text], id: id, cache: vectors, embedding: embedding).first
            }
            let sourceVectors = try zip(anchors, references).compactMap { image, ref in
                try vector(ref.language?.text ?? "", id: image.id)
            }
            for index in matches.indices where !sourceVectors.isEmpty && !matches[index].preferred {
                try Task.checkCancellation()
                let candidate = matches[index].candidate
                guard let candidateVector = try vector(matches[index].text, id: candidate.id) else { continue }
                let score = sourceVectors.reduce(0.0) { result, reference in
                    result + max(0, (SemanticRanker.cosine(reference, candidateVector) ?? 0) - 0.5) * 2
                } / Double(references.count)
                let context = matches[index].signals?.context ?? 0
                // A loose paraphrase can complement sparse tags, never erase an explicit aversion.
                if context >= 0 { matches[index].signals?.context = context + (1 - context) * 0.55 * score }
            }
        }
        var output = RankedSearchResults<Match>(limit: limit)
        for var match in matches {
            match.distance = Self.adjusted(match)
            output.insert(match, id: match.candidate.id, distance: match.distance, preferred: match.preferred)
        }
        let avoided = Set(references.flatMap { $0.language?.avoided ?? [] })
        let focused = Set(references.flatMap { $0.language?.focus ?? [] })
        let positive = Set(references.flatMap { $0.language?.positive ?? [] }).subtracting(avoided)
        return output.values.map { result in
            var match = result
            let shared = positive.intersection(match.evidence)
            let priorities = StyleLanguage.traitNames(shared.intersection(focused))
            match.signals?.sharedTraits = priorities.isEmpty ? StyleLanguage.traitNames(shared) : priorities
            match.signals?.conflictingTraits = StyleLanguage.traitNames(avoided.intersection(match.evidence))
            return match
        }
    }
}
