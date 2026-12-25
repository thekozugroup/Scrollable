import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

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

    struct Anchor: Sendable {
        let id: String
        let file: URL
    }

    private struct Candidate: Decodable {
        let id: String
        let name: String
    }

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) {
        self.cacheRoot = cacheRoot
    }

    func search(itemID: String, file: URL, vault: URL, mode: ImageSimilarityMode = .visual,
                limit: Int = 3, filters: [String: Any] = [:]) async throws -> [ReaderImageInsights.ImageReference] {
        try await search(anchors: [Anchor(id: itemID, file: file)], vault: vault, mode: mode,
                         limit: limit, filters: filters)
    }

    func search(anchors: [Anchor], vault: URL, mode: ImageSimilarityMode = .visual,
                limit: Int = 3, filters: [String: Any] = [:]) async throws -> [ReaderImageInsights.ImageReference] {
        try Task.checkCancellation()
        guard let first = anchors.first else { return [] }
        let anchorIDs = Set(anchors.map(\.id))
        guard anchorIDs.count == anchors.count else { return [] }
        var candidateFilters = filters
        candidateFilters["anchor"] = first.id
        let data = try await VaultRPC.call("image_candidates", candidateFilters, vault: vault)
        let candidates = try JSONDecoder().decode([Candidate].self, from: data)
        let model = mode == .visual ? await SimilarityModel.shared.model : nil
        try Task.checkCancellation()
        let directory = vault.resolvingSymlinksInPath().standardizedFileURL.appendingPathComponent("files", isDirectory: true)
        func isManaged(_ file: URL) -> Bool {
            file.isFileURL &&
                file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == directory.path
        }
        guard anchors.allSatisfy({ isManaged($0.file) }) else {
            throw CocoaError(.fileReadNoPermission)
        }
        let descriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { close(descriptor) }
        func matchesCurrentFile(_ path: String, name: String) -> Bool {
            let file = URL(fileURLWithPath: path)
            guard file.lastPathComponent == name, isManaged(file) else { return false }
            var info = stat()
            return fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 && (info.st_mode & S_IFMT) == S_IFREG
        }
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(mode.cacheSuffix)", root: cacheRoot)
        let themeCache = VisualFeaturePrint.themeCache(vault: vault, root: cacheRoot)
        func themes(id: String, name: String) -> Set<String> {
            guard mode == .visual else { return [] }
            return Set((try? VisualFeaturePrint.themes(id: id, name: name, directory: descriptor, cache: themeCache)) ?? [])
        }
        let referencesByID = anchors.sorted { $0.id < $1.id }
        let sources = try referencesByID.map { anchor in
            try Task.checkCancellation()
            let name = anchor.file.lastPathComponent
            let feature = try ImageComparisonFeature.managed(id: anchor.id, name: name,
                                                             directory: descriptor, cache: cache, mode: mode)
            return (feature: feature, themes: themes(id: anchor.id, name: name))
        }
        var ranked = RankedSearchResults<(candidate: Candidate, distance: Double, preferred: Bool)>(
            limit: model == nil ? limit : max(limit, min(60, limit * 4)))
        let needsThemes = sources.contains { !$0.themes.isEmpty }
        for candidate in candidates where !anchorIDs.contains(candidate.id) {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let feature = try? ImageComparisonFeature.managed(id: candidate.id, name: candidate.name,
                    directory: descriptor, cache: cache, mode: mode) else { return }
                let labels = needsThemes ? themes(id: candidate.id, name: candidate.name) : []
                var totalDistance = 0.0
                for source in sources {
                    try Task.checkCancellation()
                    guard let distance = try? source.feature.distance(to: feature) else { return }
                    totalDistance += VisualFeaturePrint.contextualDistance(distance, source.themes, labels)
                }
                let distance = totalDistance / Double(sources.count)
                let preferred = sources.count == 1 && sources[0].feature.matchesOriginal(of: feature)
                ranked.insert((candidate, distance, preferred), id: candidate.id, distance: distance, preferred: preferred)
            }
        }
        try Task.checkCancellation()
        var ordered = ranked.values.map(\.candidate)
        if let model {
            let cache = SearchFeatureCache(vault: vault, namespace: "image-embedding-gemma2-q8-r1", root: cacheRoot)
            let inputs = referencesByID.map { Candidate(id: $0.id, name: $0.file.lastPathComponent) } + ordered
            let embeddings = try await Self.embeddings(inputs, directory: descriptor, cache: cache, model: model)
            let normalized = embeddings.compactMapValues(EmbeddingGemmaProcess.normalized)
            let references = referencesByID.compactMap { normalized[$0.id] }
            let candidatesWithVectors = ranked.values.compactMap { result in
                normalized[result.candidate.id].map { (result, $0) }
            }
            if references.count == anchors.count, candidatesWithVectors.count == ordered.count {
                var reranked = RankedSearchResults<Candidate>(limit: limit)
                for (result, vector) in candidatesWithVectors {
                    try Task.checkCancellation()
                    let cosine = references.reduce(0.0) { total, reference in
                        total + (SemanticRanker.cosine(reference, vector) ?? 0)
                    } / Double(references.count)
                    let distance = 0.85 * result.distance + 0.15 * ((1 - cosine) / 2)
                    reranked.insert(result.candidate, id: result.candidate.id, distance: result.preferred ? 0 : distance,
                                    preferred: result.preferred)
                }
                ordered = reranked.values
            } else {
                ordered = Array(ordered.prefix(limit))
            }
        }
        guard !ordered.isEmpty else { return [] }
        let ids = ordered.map(\.id) + anchors.map(\.id)
        var captures: [String: Capture] = [:]
        // The list RPC accepts at most 200 related IDs per call.
        for start in stride(from: 0, to: ids.count, by: 200) {
            try Task.checkCancellation()
            let batch = Array(ids[start..<min(start + 200, ids.count)])
            let current = try await VaultRPC.call("list", ["kind": "image", "related_ids": batch,
                                                          "limit": batch.count], vault: vault)
            try Task.checkCancellation()
            for capture in try JSONDecoder().decode([Capture].self, from: current) {
                captures[capture.id] = capture
            }
        }
        guard anchors.allSatisfy({ anchor in
            guard let path = captures[anchor.id]?.file else { return false }
            return matchesCurrentFile(path, name: anchor.file.lastPathComponent)
        }) else { return [] }
        try Task.checkCancellation()
        let preference = filters["preference"] as? String
        return try ordered.compactMap { candidate in
            try Task.checkCancellation()
            guard let capture = captures[candidate.id], let path = capture.file,
                  preference == nil || capture.preference == preference,
                  matchesCurrentFile(path, name: candidate.name) else { return nil }
            return ReaderImageInsights.ImageReference(id: capture.id, title: capture.title,
                file: URL(fileURLWithPath: path), createdAt: capture.created_at,
                spaceSelectors: capture.space_ids ?? capture.spaces)
        }
    }

    private static func embeddings(_ inputs: [Candidate], directory: Int32, cache: SearchFeatureCache,
                                   model: EmbeddingGemmaProcess) async throws -> [String: [Float]] {
        var vectors: [String: [Float]] = [:]
        for start in stride(from: 0, to: inputs.count, by: 8) {
            try Task.checkCancellation()
            var pending: [(id: String, fingerprint: String, image: Data)] = []
            for candidate in inputs[start..<min(start + 8, inputs.count)] {
                guard let input = try? VisualFeaturePrint.input(id: candidate.id, name: candidate.name,
                    directory: directory, cache: cache, decode: { data, fingerprint -> [Float]? in
                        cache.vectors(from: data, id: candidate.id, fingerprint: fingerprint,
                                      dimension: SimilarityModel.dimensions, maxRows: 1, legacy: {
                            (try? JSONDecoder().decode([Float].self, from: $0)).map { [$0] }
                        })?.first
                    }) else { continue }
                switch input {
                case .cached(let vector):
                    vectors[candidate.id] = vector
                case .image(let bitmap, _, let fingerprint):
                    let data = NSMutableData()
                    guard let encoder = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString,
                                                                          1, nil) else { continue }
                    CGImageDestinationAddImage(encoder, bitmap, nil)
                    if CGImageDestinationFinalize(encoder) { pending.append((candidate.id, fingerprint, data as Data)) }
                }
            }
            guard !pending.isEmpty else { continue }
            do {
                let batch = try await model.embeddings(pending.map(\.image))
                try Task.checkCancellation()
                for (entry, vector) in zip(pending, batch) {
                    vectors[entry.id] = vector
                    cache.writeVectors([vector], id: entry.id, fingerprint: entry.fingerprint)
                }
            } catch {
                try Task.checkCancellation()
                break
            }
        }
        return vectors
    }
}
