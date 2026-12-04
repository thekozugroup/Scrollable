import Foundation
import ImageIO
import Vision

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
