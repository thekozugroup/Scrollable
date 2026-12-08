import CryptoKit
import Darwin
import Foundation
import ImageIO
import Vision

enum ImageComparisonFeature {
    case visual(VNFeaturePrintObservation)
    case composition(Composition)

    struct Composition: Codable {
        let features: [Double]
        let digest: Data
    }

    init?(data: Data, mode: ImageSimilarityMode) {
        switch mode {
        case .visual:
            guard let value = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data) else { return nil }
            self = .visual(value)
        case .composition:
            guard let value = try? JSONDecoder().decode(Composition.self, from: data),
                  value.features.count == ImageComposition.featureCount,
                  value.features.allSatisfy({ (0...1).contains($0) }),
                  value.digest.count == SHA256.byteCount else { return nil }
            self = .composition(value)
        }
    }

    func encoded() throws -> Data {
        switch self {
        case .visual(let observation):
            return try NSKeyedArchiver.archivedData(withRootObject: observation, requiringSecureCoding: true)
        case .composition(let features):
            return try JSONEncoder().encode(features)
        }
    }

    func distance(to candidate: Self) throws -> Double {
        switch (self, candidate) {
        case (.visual(let source), .visual(let match)):
            return try VisualFeaturePrint.distance(source, match)
        case (.composition(let source), .composition(let match)):
            return ImageComposition.distance(source.features, match.features)
        default:
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    func matchesOriginal(of candidate: Self) -> Bool {
        guard case .composition(let source) = self,
              case .composition(let match) = candidate else { return false }
        return source.digest == match.digest
    }

    static func managed(id: String, name: String, directory: Int32, cache: SearchFeatureCache,
                        mode: ImageSimilarityMode) throws -> Self {
        try VisualFeaturePrint.cached(id: id, name: name, directory: directory, cache: cache,
                                      decode: { Self(data: $0, mode: mode) }) { bitmap, bytes in
            let feature: Self
            switch mode {
            case .visual: feature = .visual(try VisualFeaturePrint.observation(bitmap))
            case .composition:
                feature = .composition(Composition(features: try ImageComposition.features(bitmap),
                                                   digest: Data(SHA256.hash(data: bytes))))
            }
            return (feature, try? feature.encoded())
        }
    }
}

enum VisualFeaturePrint {
    static func contextualDistance(_ visual: Double, _ source: Set<String>, _ candidate: Set<String>) -> Double {
        guard !source.isEmpty, !candidate.isEmpty else { return visual }
        let overlap = Double(source.intersection(candidate).count) / Double(min(source.count, candidate.count))
        return visual * (1 - 0.25 * overlap)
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
                         decode: (Data) -> T?) throws -> FeatureInput<T> {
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
        if let bytes = cache.read(id: id, fingerprint: fingerprint), let value = decode(bytes) { return .cached(value) }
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
                          decode: (Data) -> T?, generate: (CGImage, Data) throws -> (T, Data?)) throws -> T {
        switch try input(id: id, name: name, directory: directory, cache: cache, decode: decode) {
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
