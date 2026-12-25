import Darwin
import Foundation

enum ImageRank {
    private struct Query: Decodable {
        let vault: String
        let anchor: StyleImage
        let references: [StyleImage]?
        let limit: Int
        let mode: ImageSimilarityMode?
    }

    private struct Match: Encodable {
        let id: String
        let name: String
        let distance: Double
        let signals: ImageMatchSignals?
    }

    static func run() throws {
        let decoder = JSONDecoder()
        guard let line = readLine() else { throw CocoaError(.fileReadCorruptFile) }
        let query = try decoder.decode(Query.self, from: Data(line.utf8))
        guard (1...20).contains(query.limit) else { throw CocoaError(.fileReadCorruptFile) }
        let mode = query.mode ?? .visual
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
        let anchors = [query.anchor] + (query.references ?? [])
        guard anchors.count <= 20, let ranker = try? ImageStyleRanker(anchors: anchors, vault: vault, root: root,
            directory: directory, mode: mode, limit: query.limit) else {
            while readLine() != nil {}
            try FileHandle.standardOutput.write(contentsOf: Data("null".utf8))
            return
        }
        while let line = readLine() {
            try autoreleasepool {
                try ranker.consider(decoder.decode(StyleImage.self, from: Data(line.utf8)))
            }
        }
        let matches = try ranker.results().map {
            Match(id: $0.candidate.id, name: $0.candidate.name, distance: $0.distance, signals: $0.signals)
        }
        try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(matches))
    }
}
