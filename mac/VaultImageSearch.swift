import Darwin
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

    private struct Candidate: Decodable {
        let id: String
        let name: String
    }

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) {
        self.cacheRoot = cacheRoot
    }

    func search(itemID: String, file: URL, vault: URL, mode: ImageSimilarityMode = .visual,
                limit: Int = 3, filters: [String: Any] = [:]) async throws -> [ReaderImageInsights.ImageReference] {
        try Task.checkCancellation()
        var candidateFilters = filters
        candidateFilters["anchor"] = itemID
        let data = try await VaultRPC.call("image_candidates", candidateFilters, vault: vault)
        let candidates = try JSONDecoder().decode([Candidate].self, from: data)
        try Task.checkCancellation()
        let directory = vault.resolvingSymlinksInPath().standardizedFileURL.appendingPathComponent("files", isDirectory: true)
        guard file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == directory.path else {
            throw CocoaError(.fileReadNoPermission)
        }
        let descriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { close(descriptor) }
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(mode.cacheSuffix)", root: cacheRoot)
        let source = try ImageComparisonFeature.managed(id: itemID, name: file.lastPathComponent,
                                                       directory: descriptor, cache: cache, mode: mode)
        var ranked = RankedSearchResults<Candidate>(limit: limit)
        for candidate in candidates {
            try Task.checkCancellation()
            guard let feature = try? ImageComparisonFeature.managed(id: candidate.id, name: candidate.name,
                                                                  directory: descriptor, cache: cache, mode: mode),
                  let distance = try? source.distance(to: feature) else { continue }
            ranked.insert(candidate, id: candidate.id, distance: distance,
                          preferred: source.matchesOriginal(of: feature))
        }
        try Task.checkCancellation()
        let ordered = ranked.values
        guard !ordered.isEmpty else { return [] }
        let current = try await VaultRPC.call("list", ["kind": "image", "related_ids": [itemID] + ordered.map(\.id),
                                                       "limit": ordered.count + 1], vault: vault)
        let captures = try JSONDecoder().decode([Capture].self, from: current)
        try Task.checkCancellation()
        guard let anchor = captures.first(where: { $0.id == itemID }), let anchorPath = anchor.file else { return [] }
        let latestFile = URL(fileURLWithPath: anchorPath)
        guard latestFile.lastPathComponent == file.lastPathComponent,
              latestFile.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == directory.path else { return [] }
        let preference = filters["preference"] as? String
        return ordered.compactMap { candidate in
            guard let capture = captures.first(where: { $0.id == candidate.id }), let path = capture.file,
                  preference == nil || capture.preference == preference else { return nil }
            let file = URL(fileURLWithPath: path)
            guard file.lastPathComponent == candidate.name,
                  file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == directory.path else { return nil }
            return ReaderImageInsights.ImageReference(id: capture.id, title: capture.title,
                file: file, createdAt: capture.created_at, spaceSelectors: capture.space_ids ?? capture.spaces)
        }
    }
}
