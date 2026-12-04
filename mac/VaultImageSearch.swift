import Foundation

actor VaultImageSearch {
    #if SCROLLABLE_FIXTURE
    static let shared: VaultImageSearch = {
        let root = ProcessInfo.processInfo.environment["TMPDIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory
        return VaultImageSearch(cacheRoot: root.appendingPathComponent("NativeImageRankCache"))
    }()
    #else
    static let shared = VaultImageSearch()
    #endif
    private let cacheRoot: URL

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) {
        self.cacheRoot = cacheRoot
    }

    func search(itemID: String, file: URL, vault: URL, mode: ImageSimilarityMode = .visual,
                limit: Int = 3) async throws -> [ReaderImageInsights.ImageReference] {
        try Task.checkCancellation()
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-\(mode.cacheSuffix)", root: cacheRoot)
        let source = try featurePrint(for: file, id: itemID, cache: cache, mode: mode)
        var ranked = RankedSearchResults<ReaderImageInsights.ImageReference>(limit: limit)
        var offset = 0
        while true {
            let page = try await LocalSearchPages.page(vault: vault, offset: offset, filters: ["kind": "image"])
            for capture in page {
                try Task.checkCancellation()
                guard capture.id != itemID, let path = capture.file, path.hasPrefix("/") else { continue }
                let file = URL(fileURLWithPath: path)
                guard let feature = try? featurePrint(for: file, id: capture.id, cache: cache, mode: mode),
                      let distance = try? source.distance(to: feature) else { continue }
                let hit = ReaderImageInsights.ImageReference(id: capture.id, title: capture.title,
                                                             file: file, createdAt: capture.created_at)
                ranked.insert(hit, id: capture.id, distance: distance)
            }
            guard page.count == LocalSearchPages.pageSize else { break }
            offset += page.count
        }
        try Task.checkCancellation()
        return ranked.values
    }

    private func featurePrint(for file: URL, id: String, cache: SearchFeatureCache, mode: ImageSimilarityMode) throws -> ImageComparisonFeature {
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
        guard values.isRegularFile == true else { throw CocoaError(.fileReadUnknown) }
        let fingerprint = SearchFeatureCache.digest(
            "\(file.path)\u{0}\(values.fileSize ?? -1)\u{0}\(values.contentModificationDate?.timeIntervalSince1970 ?? -1)"
        )
        if let data = cache.read(id: id, fingerprint: fingerprint),
           let observation = ImageComparisonFeature(data: data, mode: mode) {
            return observation
        }
        guard let image = ReaderImageInsights.thumbnail(for: file, maxPixels: 512) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let observation = try ImageComparisonFeature(image: image, mode: mode)
        try Task.checkCancellation()
        if let data = try? observation.encoded() {
            cache.write(data, id: id, fingerprint: fingerprint)
        }
        return observation
    }
}
