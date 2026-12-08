import Darwin
import Foundation

enum ImageRank {
    private struct Image: Decodable {
        let id: String
        let name: String
    }

    private struct Query: Decodable {
        let vault: String
        let anchor: Image
        let limit: Int
        let mode: ImageSimilarityMode?
    }

    private struct Match: Encodable {
        let id: String
        let name: String
        let distance: Double
    }

    static func run() throws {
        let decoder = JSONDecoder()
        guard let line = readLine() else { throw CocoaError(.fileReadCorruptFile) }
        let query = try decoder.decode(Query.self, from: Data(line.utf8))
        guard (1...20).contains(query.limit) else { throw CocoaError(.fileReadCorruptFile) }
        let mode = query.mode ?? .visual
        let namespace = "image-v1-agent-\(mode.cacheSuffix)"
        let vault = URL(fileURLWithPath: query.vault, isDirectory: true).resolvingSymlinksInPath()
        let files = vault.appendingPathComponent("files", isDirectory: true)
        let directory = open(files.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard directory >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { close(directory) }
        #if SCROLLABLE_FIXTURE
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ImageRankCache")
        #else
        let root = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")
        #endif
        let cache = SearchFeatureCache(vault: vault, namespace: namespace, root: root)
        let themeCache = VisualFeaturePrint.themeCache(vault: vault, root: root)
        func themes(_ image: Image) -> Set<String> {
            guard mode == .visual else { return [] }
            return Set((try? VisualFeaturePrint.themes(id: image.id, name: image.name, directory: directory, cache: themeCache)) ?? [])
        }

        func feature(_ image: Image) throws -> ImageComparisonFeature {
            try ImageComparisonFeature.managed(id: image.id, name: image.name, directory: directory, cache: cache, mode: mode)
        }
        guard let source = try? feature(query.anchor) else {
            while readLine() != nil {}
            try FileHandle.standardOutput.write(contentsOf: Data("null".utf8))
            return
        }
        var ranked = RankedSearchResults<Match>(limit: query.limit)
        let sourceThemes = themes(query.anchor)
        while let line = readLine() {
            let image = try decoder.decode(Image.self, from: Data(line.utf8))
            guard image.id != query.anchor.id else { continue }
            autoreleasepool {
                guard let candidate = try? feature(image),
                      let visual = try? source.distance(to: candidate) else { return }
                let distance = VisualFeaturePrint.contextualDistance(visual, sourceThemes,
                    sourceThemes.isEmpty ? [] : themes(image))
                ranked.insert(Match(id: image.id, name: image.name, distance: distance),
                              id: image.id, distance: distance,
                              preferred: source.matchesOriginal(of: candidate))
            }
        }
        try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(ranked.values))
    }

}
