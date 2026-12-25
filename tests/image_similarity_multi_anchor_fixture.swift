import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct ImageSimilarityMultiAnchorFixture {
    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = root.appendingPathComponent("no-model")
        let empty = SimilarityModel(cacheRoot: cache, executable: URL(fileURLWithPath: "/usr/bin/false"))
        let absent = await empty.cachedModel()
        precondition(absent == nil && empty.state == .idle && !FileManager.default.fileExists(atPath: cache.path))
        let weights = root.appendingPathComponent("model-fixture")
        let data = Data(repeating: 42, count: 2 * 1024 * 1024 + 1)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        func verified() async throws -> Bool {
            try await SimilarityModel.verified(weights, size: Int64(data.count), hash: digest)
        }
        let missing = try await verified()
        try data.write(to: weights)
        let valid = try await verified()
        try data.dropLast().write(to: weights)
        let short = try await verified()
        try Data(repeating: 41, count: data.count).write(to: weights)
        let corrupt = try await verified()
        precondition(!missing && valid && !short && !corrupt)
        let link = root.appendingPathComponent("weights-link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: weights)
        do {
            _ = try await SimilarityModel.verified(link, size: Int64(data.count), hash: digest)
            preconditionFailure("A symlink was used as a model")
        } catch is CocoaError {}

        let vault = root.appendingPathComponent("Library")
        let search = VaultImageSearch(cacheRoot: root.appendingPathComponent("SearchCache"))
        var images: [VaultImageSearch.Anchor] = []
        for index in 0..<6 {
            let file = root.appendingPathComponent("Image \(index).png")
            try draw(index, to: file)
            let data = try await VaultRPC.call("save", ["title": "Image \(index)", "kind": "image",
                                                       "file": file.path], vault: vault)
            let capture = try JSONDecoder().decode(Capture.self, from: data)
            images.append(.init(id: capture.id, file: URL(fileURLWithPath: capture.file!)))
        }

        let anchors = Array(images.prefix(2))
        let directory = open(vault.appendingPathComponent("files").path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        precondition(directory >= 0)
        defer { close(directory) }
        let themes = VisualFeaturePrint.themeCache(vault: vault, root: root.appendingPathComponent("OracleCache"))

        for mode in [ImageSimilarityMode.visual, .composition] {
            let cache = SearchFeatureCache(vault: vault, namespace: mode.cacheSuffix, root: root.appendingPathComponent("OracleCache"))
            let labels = images.map { image -> Set<String> in
                guard mode == .visual else { return [] }
                return Set((try? VisualFeaturePrint.themes(id: image.id, name: image.file.lastPathComponent,
                                                           directory: directory, cache: themes)) ?? [])
            }
            let features = try images.map { image in
                try ImageComparisonFeature.managed(id: image.id, name: image.file.lastPathComponent,
                                                   directory: directory, cache: cache, mode: mode)
            }
            let scores = try images.indices.dropFirst(2).map { index in
                let distances = try anchors.indices.map { anchor in
                    let raw = try features[anchor].distance(to: features[index])
                    return VisualFeaturePrint.contextualDistance(raw, labels[anchor], labels[index])
                }
                return (distances.reduce(0, +) / Double(anchors.count), images[index].id)
            }
            let expected = scores.sorted { $0 < $1 }.map { $0.1 }
            let matches = try await search.search(anchors: anchors, vault: vault, mode: mode, limit: 4)
            precondition(matches.map(\.id) == expected)
            let reversed = try await search.search(anchors: Array(anchors.reversed()), vault: vault, mode: mode, limit: 2)
            precondition(reversed.map(\.id) == Array(expected.prefix(2)))
            let legacy = try await search.search(itemID: anchors[0].id, file: anchors[0].file, vault: vault, mode: mode)
            let single = try await search.search(anchors: [anchors[0]], vault: vault, mode: mode)
            precondition(single.map(\.id) == legacy.map(\.id))
        }

        let stale = VaultImageSearch.Anchor(id: anchors[1].id, file: images[2].file)
        let staleMatches = try await search.search(anchors: [anchors[0], stale], vault: vault)
        precondition(staleMatches.isEmpty)
        _ = try await VaultRPC.call("update", ["id": anchors[1].id, "trashed": true], vault: vault)
        let trashedAnchorMatches = try await search.search(anchors: anchors, vault: vault)
        precondition(trashedAnchorMatches.isEmpty)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await search.search(anchors: anchors, vault: vault)
        }
        do {
            _ = try await cancelled.value
            preconditionFailure("Cancelled multi-anchor search returned results")
        } catch is CancellationError {}
    }

    private static func draw(_ index: Int, to file: URL) throws {
        let context = CGContext(data: nil, width: 160, height: 160, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(gray: CGFloat(index) / 6, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 160, height: 160))
        context.setFillColor(red: 0.2, green: 0.7, blue: 0.9, alpha: 1)
        let shape = CGRect(x: CGFloat(10 + index * 12), y: CGFloat(15 + index * 4),
                           width: CGFloat(100 - index * 9), height: CGFloat(35 + index * 12))
        if index.isMultiple(of: 2) { context.fillEllipse(in: shape) } else { context.fill(shape) }
        let writer = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
    }
}
