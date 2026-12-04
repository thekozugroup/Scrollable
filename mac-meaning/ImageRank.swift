import Darwin
import Foundation
import ImageIO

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
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("ImageRankCache")
        let cache = SearchFeatureCache(vault: vault, namespace: namespace, root: scratch)
        #else
        let cache = SearchFeatureCache(vault: vault, namespace: namespace)
        #endif

        guard let source = try? feature(query.anchor, directory: directory, cache: cache, mode: mode) else {
            while readLine() != nil {}
            try FileHandle.standardOutput.write(contentsOf: Data("null".utf8))
            return
        }
        var ranked = RankedSearchResults<Match>(limit: query.limit)
        while let line = readLine() {
            let image = try decoder.decode(Image.self, from: Data(line.utf8))
            guard image.id != query.anchor.id else { continue }
            autoreleasepool {
                guard let candidate = try? feature(image, directory: directory, cache: cache, mode: mode),
                      let distance = try? source.distance(to: candidate) else { return }
                ranked.insert(Match(id: image.id, distance: distance), id: image.id, distance: distance)
            }
        }
        try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(ranked.values))
    }

    private static func feature(_ image: Image, directory: Int32, cache: SearchFeatureCache, mode: ImageSimilarityMode) throws -> ImageComparisonFeature {
        let name = image.name
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else {
            throw CocoaError(.fileReadNoPermission)
        }
        let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw CocoaError(.fileReadNoPermission) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        let limit = 64 * 1024 * 1024
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size > 0, info.st_size <= limit else { throw CocoaError(.fileReadUnknown) }
        let fingerprint = SearchFeatureCache.digest("\(name)\u{0}\(info.st_dev):\(info.st_ino):\(info.st_size):\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec)")
        if let bytes = cache.read(id: image.id, fingerprint: fingerprint),
           let observation = ImageComparisonFeature(data: bytes, mode: mode) {
            return observation
        }
        guard let bytes = try file.read(upToCount: limit + 1), bytes.count <= limit,
              let source = CGImageSourceCreateWithData(bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 32768, height <= 32768, width <= 100_000_000 / height,
              let bitmap = VisualFeaturePrint.thumbnail(source) else { throw CocoaError(.fileReadCorruptFile) }
        let observation = try ImageComparisonFeature(image: bitmap, mode: mode)
        if let bytes = try? observation.encoded() {
            cache.write(bytes, id: image.id, fingerprint: fingerprint)
        }
        return observation
    }
}
