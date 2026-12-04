import Foundation
import ImageIO
import Vision

enum ImageComparisonFeature {
    case visual(VNFeaturePrintObservation)
    case composition([Double])

    init(image: CGImage, mode: ImageSimilarityMode) throws {
        switch mode {
        case .visual: self = .visual(try VisualFeaturePrint.observation(image))
        case .composition: self = .composition(try ImageComposition.features(image))
        }
    }

    init?(data: Data, mode: ImageSimilarityMode) {
        switch mode {
        case .visual:
            guard let value = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data) else { return nil }
            self = .visual(value)
        case .composition:
            guard let value = try? JSONDecoder().decode([Double].self, from: data),
                  value.count == ImageComposition.featureCount,
                  value.allSatisfy({ (0...1).contains($0) }) else { return nil }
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
            return ImageComposition.distance(source, match)
        default:
            throw CocoaError(.fileReadCorruptFile)
        }
    }
}

enum VisualFeaturePrint {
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
