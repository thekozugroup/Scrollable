import CryptoKit
import Darwin
import Foundation
import ImageIO
import Vision

struct ImageComparisonFeature {
    let appearance: ImageAppearance
    private let observation: VNFeaturePrintObservation?
    private let digest: Data

    private struct Stored: Codable {
        let appearance: ImageAppearance
        let observation: Data?
        let digest: Data
    }

    private init?(data: Data, mode: ImageSimilarityMode) {
        guard let stored = try? PropertyListDecoder().decode(Stored.self, from: data), stored.appearance.isValid,
              stored.digest.count == SHA256.byteCount else { return nil }
        let observation: VNFeaturePrintObservation?
        if mode == .visual {
            guard let archive = stored.observation,
                  let decoded = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self,
                                                                        from: archive) else { return nil }
            observation = decoded
        } else {
            // Appearance is identical in both caches. Graphs do not need to unarchive Vision observations.
            observation = nil
        }
        self.init(appearance: stored.appearance, observation: observation, digest: stored.digest)
    }

    private init(appearance: ImageAppearance, observation: VNFeaturePrintObservation?, digest: Data) {
        self.appearance = appearance
        self.observation = observation
        self.digest = digest
    }

    func distance(to candidate: Self, differences: ImageAppearance.Differences? = nil) throws -> Double {
        if matchesOriginal(of: candidate) { return 0 }
        switch (observation, candidate.observation) {
        case (.some(let source), .some(let match)):
            let vision = try VisualFeaturePrint.distance(source, match)
            guard vision.isFinite, vision >= 0 else { throw CocoaError(.fileReadCorruptFile) }
            return Self.visualDistance(differences?.overall ?? appearance.distance(to: candidate.appearance), vision: vision)
        case (nil, nil):
            return appearance.composition.distance(to: candidate.appearance.composition)
        default:
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    static func visualDistance(_ appearance: Double, vision: Double) -> Double {
        // shortcut: Fixed weights until a labeled library can calibrate style, layout, and subject.
        0.80 * appearance + 0.20 * (vision / (0.45 + vision))
    }

    func matchesOriginal(of candidate: Self) -> Bool { digest == candidate.digest }

    static func managed(id: String, name: String, directory: Int32, cache: SearchFeatureCache,
                        mode: ImageSimilarityMode, fallback: SearchFeatureCache? = nil) throws -> Self {
        try VisualFeaturePrint.cached(id: id, name: name, directory: directory, cache: cache,
                                      fallback: fallback, decode: { Self(data: $0, mode: mode) }) { bitmap, bytes in
            let appearance = try ImageAppearance.make(bitmap)
            let observation = mode == .visual ? try VisualFeaturePrint.observation(bitmap) : nil
            let digest = Data(SHA256.hash(data: bytes))
            let feature = Self(appearance: appearance, observation: observation, digest: digest)
            return (feature, try? feature.encoded())
        }
    }

    private func encoded() throws -> Data {
        let archive = try observation.map {
            try NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true)
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(Stored(appearance: appearance, observation: archive, digest: digest))
    }
}

enum VisualFeaturePrint {
    static func contextualDistance(_ visual: Double, _ source: Set<String>, _ candidate: Set<String>) -> Double {
        guard !source.isEmpty, !candidate.isEmpty else { return visual }
        let shared = source.intersection(candidate).count
        let overlap = Double(shared) / Double(source.count + candidate.count - shared)
        return visual * (1 - 0.06 * overlap)
    }

    static func themeCache(vault: URL, root: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) -> SearchFeatureCache {
        SearchFeatureCache(vault: vault, namespace: "image-themes-vision-r2", root: root)
    }

    static func themes(id: String, name: String, directory: Int32, cache: SearchFeatureCache) throws -> [String] {
        try cached(id: id, name: name, directory: directory, cache: cache,
                   decode: { try? JSONDecoder().decode([String].self, from: $0) }) { bitmap, _ in
            let request = VNClassifyImageRequest()
            request.revision = VNClassifyImageRequestRevision2
            try VNImageRequestHandler(cgImage: bitmap).perform([request])
            let labels = (request.results ?? []).filter { $0.confidence >= 0.18 }
                .sorted { $0.confidence > $1.confidence }.prefix(8)
                .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
            return (labels, try? JSONEncoder().encode(labels))
        }
    }

    enum FeatureInput<T> {
        case cached(T)
        case image(CGImage, Data, fingerprint: String)
    }

    static func input<T>(id: String, name: String, directory: Int32, cache: SearchFeatureCache,
                         fallback: SearchFeatureCache? = nil, decode: (Data, String) -> T?) throws -> FeatureInput<T> {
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
        if let bytes = cache.read(id: id, fingerprint: fingerprint), let value = decode(bytes, fingerprint) { return .cached(value) }
        if let bytes = fallback?.read(id: id, fingerprint: fingerprint), let value = decode(bytes, fingerprint) { return .cached(value) }
        guard let bytes = try file.read(upToCount: limit + 1), bytes.count <= limit,
              let source = CGImageSourceCreateWithData(bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 32768, height <= 32768, width <= 100_000_000 / height,
              let bitmap = thumbnail(source) else { throw CocoaError(.fileReadCorruptFile) }
        return .image(bitmap, bytes, fingerprint: fingerprint)
    }

    static func cached<T>(id: String, name: String, directory: Int32, cache: SearchFeatureCache,
                          fallback: SearchFeatureCache? = nil, decode: (Data) -> T?, generate: (CGImage, Data) throws -> (T, Data?)) throws -> T {
        switch try input(id: id, name: name, directory: directory, cache: cache, fallback: fallback, decode: { data, _ in decode(data) }) {
        case .cached(let value):
            return value
        case .image(let bitmap, let bytes, let fingerprint):
            let (value, encoded) = try generate(bitmap, bytes)
            try Task.checkCancellation()
            if let encoded { cache.write(encoded, id: id, fingerprint: fingerprint) }
            return value
        }
    }

    static func thumbnail(_ source: CGImageSource) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
        ] as CFDictionary)
    }

    static func observation(_ image: CGImage) throws -> VNFeaturePrintObservation {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let result = request.results?.first else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }

    static func distance(_ source: VNFeaturePrintObservation, _ candidate: VNFeaturePrintObservation) throws -> Double {
        var distance: Float = 0
        try source.computeDistance(&distance, to: candidate)
        return Double(distance)
    }
}
