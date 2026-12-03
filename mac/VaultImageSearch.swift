import Foundation
import Vision

actor VaultImageSearch {
    static let shared = VaultImageSearch()
    private let cacheRoot: URL

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) {
        self.cacheRoot = cacheRoot
    }

    func search(itemID: String, file: URL, vault: URL) async throws -> [ReaderImageInsights.ImageReference] {
        try Task.checkCancellation()
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-vision-r2", root: cacheRoot)
        let source = try featurePrint(for: file, id: itemID, cache: cache)
        var ranked = RankedSearchResults<ReaderImageInsights.ImageReference>(limit: 3)
        var offset = 0
        while true {
            let page = try await LocalSearchPages.page(vault: vault, offset: offset, filters: ["kind": "image"])
            for capture in page {
                try Task.checkCancellation()
                guard capture.id != itemID, let path = capture.file, path.hasPrefix("/") else { continue }
                let file = URL(fileURLWithPath: path)
                guard let feature = try? featurePrint(for: file, id: capture.id, cache: cache) else { continue }
                var distance: Float = 0
                guard (try? source.computeDistance(&distance, to: feature)) != nil else { continue }
                let hit = ReaderImageInsights.ImageReference(id: capture.id, title: capture.title, file: file)
                ranked.insert(hit, id: capture.id, distance: Double(distance))
            }
            guard page.count == LocalSearchPages.pageSize else { break }
            offset += page.count
        }
        try Task.checkCancellation()
        return ranked.values
    }

    private func featurePrint(for file: URL, id: String, cache: SearchFeatureCache) throws -> VNFeaturePrintObservation {
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
        guard values.isRegularFile == true else { throw CocoaError(.fileReadUnknown) }
        let fingerprint = SearchFeatureCache.digest(
            "\(file.path)\u{0}\(values.fileSize ?? -1)\u{0}\(values.contentModificationDate?.timeIntervalSince1970 ?? -1)"
        )
        if let data = cache.read(id: id, fingerprint: fingerprint),
           let observation = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data) {
            return observation
        }
        guard let image = ReaderImageInsights.thumbnail(for: file, maxPixels: 512) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let observation = request.results?.first else { throw CocoaError(.fileReadCorruptFile) }
        try Task.checkCancellation()
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: observation, requiringSecureCoding: true) {
            cache.write(data, id: id, fingerprint: fingerprint)
        }
        return observation
    }
}
