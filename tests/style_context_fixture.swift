import Darwin
import Foundation
import NaturalLanguage

@main
enum StyleContextFixture {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let cache = root.appendingPathComponent("StyleCache")
        let files = root.appendingPathComponent("design-cards")
        let directory = open(files.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        precondition(directory >= 0)
        defer { close(directory) }

        func image(_ id: String, _ style: Int, _ subject: Int, tags: [String] = [], note: String? = nil,
                   summary: String? = nil, preference: String = "neutral") -> StyleImage {
            StyleImage(id: id, name: "style-\(style)-subject-\(subject).png", tags: tags,
                       note: note, description: summary, preference: preference)
        }
        func rank(_ anchors: [StyleImage], _ pool: [StyleImage], _ mode: ImageSimilarityMode = .visual,
                  _ limit: Int = 20) throws -> [ImageStyleRanker.Match] {
            let ranker = try ImageStyleRanker(anchors: anchors, vault: root, root: cache, directory: directory,
                                              mode: mode, limit: limit)
            for candidate in pool { try ranker.consider(candidate) }
            let results = try ranker.results()
            precondition(results.allSatisfy { result in
                if mode == .composition { return result.signals == nil }
                guard let signals = result.signals else { return false }
                let values = [signals.palette, signals.texture, signals.composition, result.distance]
                return values.allSatisfy { (0...1).contains($0) } && (-1...1).contains(signals.context ?? 0)
            })
            return results
        }
        // Same pixels, different stated reasons. Lexical matching must also work offline
        // if no Natural Language model is installed.
        let anchor = image("reference", 0, 0, tags: ["gradients"], note: "Love airy serif type but don’t like gradients.")
        let avoided = image("a", 0, 1, tags: ["gradient", "sans-serif"])
        let aligned = image("b", 0, 1, summary: "Serif typography and white space")
        let plain = image("plain", 0, 0)
        let choices = [avoided, aligned]
        let baseline = try rank([plain], choices)
        precondition(baseline.first?.candidate.id == "a" && baseline.first?.signals?.context == nil)
        let positive = try rank([anchor], choices)
        precondition(positive.first?.candidate.id == "b" && (positive.first?.signals?.context ?? 0) > 0)
        precondition((positive.last?.signals?.context ?? 0) < 0)
        let matchSignals = positive[0].signals!
        precondition(matchSignals.sharedTraits.contains("serif") && matchSignals.sharedTraits.contains("white space"))
        precondition(positive[1].signals?.conflictingTraits == ["gradients"])
        let publicSignals = String(decoding: try JSONEncoder().encode(matchSignals), as: UTF8.self)
        precondition(!publicSignals.contains("serif") && !publicSignals.contains("Traits"))
        precondition(StyleLanguage.traitNames(["clientName", "private"]).isEmpty)
        let preference = StyleLanguage(image("contrast", 0, 0,
            note: "Prefer airy sans-serif over condensed serif. Use soft contrast rather than shadows."))
        precondition(preference.positive.isSuperset(of: ["whitespace", "sans", "softcontrast"]))
        precondition(preference.avoided.isSuperset(of: ["serif", "condensed", "shadow"]))
        let revised = image("reference", 0, 0, note: "Love gradients. Avoid serif type.")
        let reversed = try rank([revised], choices)
        precondition(reversed.first?.candidate.id == "a")
        let repeatRank = try rank([anchor], choices.reversed())
        precondition(repeatRank.map(\.distance) == positive.map(\.distance))
        let composition = try rank([anchor], choices, .composition)
        precondition(composition.first?.candidate.id == "a")
        let rated = [image("d", 0, 2, preference: "dislike"), image("e", 0, 2), image("f", 0, 2, preference: "like")]
        let ratings = try rank([plain], rated)
        precondition(ratings.map(\.candidate.id) == ["f", "e", "d"])
        let duplicate = image("duplicate", 0, 0, note: "gradient", preference: "dislike")
        let exact = try rank([anchor], choices + [anchor, duplicate])
        precondition(exact.count == 3 && exact.first?.preferred == true && exact.first?.distance == 0)
        let second = image("second", 2, 1, tags: ["hairlines", "restrained palette"])
        let joint = try rank([anchor, second], choices + [second, anchor] + rated)
        let reverse = try rank([second, anchor], rated + choices, .visual, 2)
        precondition(joint.count == 5 && Array(joint.prefix(2).map(\.candidate.id)) == reverse.map(\.candidate.id))
        let language = StyleLanguage(image("c", 0, 2, tags: ["paper grain"], note: "Not only white space. No shadows. Love grids."))
        precondition(language.positive.isSuperset(of: ["whitespace", "grid", "paper", "grain"]))
        precondition(language.avoided == ["shadow"])
        let detailed = StyleLanguage(image("d", 0, 2, tags: ["print", "book", "blue", "paper", "poster"],
            note: "Dislike gradients, I like grids. I don’t want high contrast or drop shadows.",
            summary: "Book and poster in blue ink on paper. Decorative colour illustration."))
        precondition(detailed.avoided == ["gradient", "highcontrast", "shadow"])
        precondition(detailed.affinity(with: ["grid"])! > detailed.affinity(with: ["print", "blue", "paper", "book", "poster"])!)
        precondition(detailed.affinity(with: ["grid", "softcontrast"])! > 0.70)
        let mixed = StyleLanguage(image("m", 0, 2, note: "Like a grid. No gradients."))
        precondition(mixed.affinity(with: ["grid", "gradient"])! < 0)
        let conflict = try rank([image("x", 0, 0, note: "Like grids but not gradients.")],
            [image("y", 0, 1, tags: ["grid", "gradient"]), image("z", 0, 1, tags: ["grid"])])
        precondition(conflict[0].candidate.id == "z" && (conflict[1].signals?.context ?? 0) < 0)
        let comma = StyleLanguage(image("comma", 1, 2, note: "No gradients, generous whitespace. Avoid drop shadows, rounded corners."))
        precondition(comma.positive.contains("whitespace") && comma.avoided == ["gradient", "shadow", "rounded"])
        // A failed or zero-norm second batch must leave every distance on the same scale.
        let vector = [Float](repeating: 1, count: SimilarityModel.dimensions)
        var partial = [plain.id: vector, "a": vector]
        for invalid in [nil, [Float](repeating: 0, count: vector.count), [1, 2], [Float](repeating: .nan, count: vector.count)] {
            partial["b"] = invalid
            let fallback = try VaultImageSearch.applyingEmbeddings(partial, sources: [plain], to: baseline, limit: 2)
            precondition(fallback.map(\.distance) == baseline.map(\.distance) && fallback.first?.signals?.embedding == nil)
        }
        partial["b"] = vector.map { -$0 }
        let complete = try VaultImageSearch.applyingEmbeddings(partial, sources: [plain], to: baseline, limit: 2)
        precondition(complete[0].signals?.embedding ?? 0 > 0.99 && complete[1].signals?.embedding ?? 1 < 0.01)
        let empty = StyleLanguage(plain)
        precondition(empty.affinity(with: ["blue"]) == nil)
        let noEnglish = StyleLanguage(image("korean", 0, 2, tags: ["한글 서체"]))
        precondition(noEnglish.affinity(with: ["한글", "서체"]) == 1)
        var curation = ImageCuration()
        let pick = ImageCuration.Image(id: "x", title: "", file: files)
        curation.togglePick(pick)
        curation.addReference(pick)
        curation.addReference(pick)
        curation.togglePick(pick)
        precondition(curation.references == [pick] && curation.picks.isEmpty)
        curation.hiddenSpace = "source"
        curation.useBuiltIn = true
        let kept = ImageCuration.Image(id: "kept", title: "", file: files)
        curation.togglePick(kept)
        curation.discard(["unrelated"])
        precondition(curation.references == [pick] && curation.picks == [kept])
        curation.discard(["kept"])
        precondition(curation.references == [pick] && curation.picks.isEmpty)
        precondition(curation.hiddenSpace == "source" && curation.useBuiltIn)
        curation.discard(["x"])
        precondition(curation.references.isEmpty)

        // Shift subject and foreground/background colors across the same three visual families.
        let descriptions = ["editorial serif typography with fine rules and whitespace",
                            "bold sans typography geometric split blocks and stripes",
                            "technical grid fine ticks and monospaced labels"]
        let languageHints = ["Spacious serif type and fine rules", "Bold geometric blocks, stripes and sans type",
                             "Love fine technical grids and monospaced labels"]
        var gallery = [StyleImage]()
        for style in 0..<3 {
            for subject in 0..<4 {
                gallery.append(image("\(style)/\(subject)", style, subject, summary: descriptions[style]))
            }
        }
        var old = 0, new = 0
        for style in 0..<3 {
            for subject in 2..<4 {
                let id = "\(style)/\(subject)"
                let targets = gallery.filter { $0.id != id }
                func hits(_ matches: [ImageStyleRanker.Match]) -> Int {
                    matches.prefix(3).filter { $0.candidate.id.hasPrefix("\(style)/") }.count
                }
                let original = try rank([image(id, style, subject)], targets)
                let contextual = try rank([image(id, style, subject, note: languageHints[style])], targets)
                old += hits(original)
                new += hits(contextual)
                precondition(contextual[0].candidate.id.hasPrefix("\(style)/"))
            }
        }
        precondition(new >= old && new >= 15)
        print("Style context, same-pixel controls and preference edits passed. Design card top-3 hits with pixels \(old)/18, with context \(new)/18.")
    }
}
