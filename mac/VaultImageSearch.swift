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

    struct UnavailableReferences: LocalizedError {
        let ids: Set<String>
        var errorDescription: String? {
            ids.count == 1 ? "A search reference is unavailable. Restore it from Trash or edit the search."
                : "\(ids.count) search references are unavailable. Restore them from Trash or edit the search."
        }
    }

    private struct Inputs: Decodable {
        let anchors, candidates: [StyleImage]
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
                limit: Int = 3, filters: [String: Any] = [:], savedReferences: [String] = [],
                useBuiltIn: Bool = false) async throws -> [ReaderImageInsights.ImageReference] {
        try Task.checkCancellation()
        guard let first = anchors.first, limit > 0 else { return [] }
        // Saved searches persist IDs only. Resolve them in the same snapshot as the candidates.
        let anchorIDs = anchors.map(\.id) + savedReferences
        guard Set(anchorIDs).count == anchorIDs.count else { return [] }
        var candidateFilters = filters
        candidateFilters["anchor"] = first.id
        candidateFilters["reference_ids"] = Array(anchorIDs.dropFirst())
        let data = try await VaultRPC.call("image_similarity_inputs", candidateFilters, vault: vault)
        let inputs = try JSONDecoder().decode(Inputs.self, from: data)
        let available = inputs.anchors.map(\.id)
        if !savedReferences.isEmpty, available != anchorIDs {
            let missing = Set(anchorIDs).subtracting(available)
            if !missing.isEmpty { throw UnavailableReferences(ids: missing) }
        }
        guard available == anchorIDs,
              zip(anchors, inputs.anchors).allSatisfy({ $0.id == $1.id && $0.file.lastPathComponent == $1.name }) else { return [] }
        let model = mode == .visual && !useBuiltIn ? await SimilarityModel.shared.cachedModel() : nil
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
        let ranker = try ImageStyleRanker(anchors: inputs.anchors, vault: vault, root: cacheRoot, directory: descriptor,
                                          mode: mode, limit: model == nil ? limit : max(32, limit))
        for candidate in inputs.candidates {
            try Task.checkCancellation()
            try autoreleasepool { try ranker.consider(candidate) }
        }
        try Task.checkCancellation()
        var ordered = try ranker.results()
        if let model, !ordered.isEmpty {
            let cache = imageVectorCache(vault)
            let sources = inputs.anchors.sorted { $0.id < $1.id }
            let embeddings = try await Self.embeddings(sources + ordered.map(\.candidate), directory: descriptor, cache: cache, model: model)
            ordered = try Self.applyingEmbeddings(embeddings, sources: sources, to: ordered, limit: limit)
        }
        guard !ordered.isEmpty else { return [] }
        let ids = ordered.map(\.candidate.id) + anchorIDs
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
        guard inputs.anchors.allSatisfy({ anchor in
            guard let path = captures[anchor.id]?.file else { return false }
            return matchesCurrentFile(path, name: anchor.name)
        }) else { return [] }
        try Task.checkCancellation()
        let preference = filters["preference"] as? String
        return try ordered.compactMap { result in
            let candidate = result.candidate
            try Task.checkCancellation()
            guard let capture = captures[candidate.id], let path = capture.file,
                  preference == nil || capture.preference == preference,
                  (filters["exclude_space"] as? String).map({ excluded in
                      !(capture.space_ids ?? []).contains(excluded) && !capture.spaces.contains(excluded)
                  }) ?? true,
                  matchesCurrentFile(path, name: candidate.name) else { return nil }
            return ReaderImageInsights.ImageReference(id: capture.id, title: capture.title,
                file: URL(fileURLWithPath: path), createdAt: capture.created_at,
                spaceSelectors: capture.space_ids ?? capture.spaces, signals: result.signals)
        }
    }

    static func applyingEmbeddings(_ embeddings: [String: [Float]], sources: [StyleImage],
                                   to ordered: [ImageStyleRanker.Match], limit: Int) throws -> [ImageStyleRanker.Match] {
        let normalized = embeddings.compactMapValues(EmbeddingGemmaProcess.normalized)
        let references = sources.compactMap { normalized[$0.id] }
        // Never compare a partially processed batch with candidates still on the original scale.
        guard !references.isEmpty, references.count == sources.count,
              ordered.allSatisfy({ $0.preferred || normalized[$0.candidate.id] != nil }) else {
            return Array(ordered.prefix(limit))
        }
        var reranked = RankedSearchResults<ImageStyleRanker.Match>(limit: limit)
        for var result in ordered {
            try Task.checkCancellation()
            let id = result.candidate.id
            if !result.preferred, let vector = normalized[id] {
                let cosine = references.reduce(0.0) { total, reference in
                    total + (SemanticRanker.cosine(reference, vector) ?? 0)
                } / Double(references.count)
                let semantic = min(1, max(0, (1 - cosine) / 2))
                result.distance = 0.85 * result.distance + 0.15 * semantic
                result.signals?.embedding = 1 - semantic
            }
            reranked.insert(result, id: id, distance: result.distance, preferred: result.preferred)
        }
        return reranked.values
    }

    private func imageVectorCache(_ vault: URL) -> SearchFeatureCache {
        SearchFeatureCache(vault: vault, namespace: "image-embedding-gemma2-q8-r1", root: cacheRoot)
    }

    func graphVectors(_ images: [StyleImage], vault: URL, model: EmbeddingGemmaProcess) async throws -> [String: [Float]] {
        let directory = vault.resolvingSymlinksInPath().appendingPathComponent("files", isDirectory: true)
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { return [:] }
        defer { close(fd) }
        let raw = try await Self.embeddings(images, directory: fd, cache: imageVectorCache(vault), model: model)
        let vectors = raw.compactMapValues(EmbeddingGemmaProcess.normalized)
        return vectors.count == images.count ? vectors : [:]
    }

    private static func embeddings(_ inputs: [StyleImage], directory: Int32, cache: SearchFeatureCache,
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
