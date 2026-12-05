import CoreGraphics
import Foundation

enum ImageSimilarityMode: String, Codable {
    case visual, composition

    var cacheSuffix: String { self == .visual ? "vision-r2" : "composition-v1-digest" }
}

enum ImageComposition {
    static let featureCount = 8 * 8 * 3

    static func features(_ image: CGImage) throws -> [Double] {
        let size = 64
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                     bytesPerRow: size * 4, space: space,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(bounds)
        context.interpolationQuality = .medium
        context.draw(image, in: bounds)

        let light = (0..<(size * size)).map { index in
            let offset = 4 * index
            return (0.213 * Double(pixels[offset]) + 0.715 * Double(pixels[offset + 1])
                    + 0.072 * Double(pixels[offset + 2])) / 255
        }
        let ordered = light.sorted()
        let center = ordered[ordered.count / 2]
        let range = max(0.1, ordered[ordered.count * 95 / 100] - ordered[ordered.count * 5 / 100])
        let cells = 8
        let perCell = size / cells
        var features = [Double](repeating: 0, count: featureCount)
        for y in 0..<size {
            for x in 0..<size {
                let pixel = y * size + x
                let cell = ((y / perCell) * cells + x / perCell) * 3
                let value = light[pixel]
                features[cell] += min(1, abs(value - center) / range)
                if x + 1 < size { features[cell + 1] += min(1, abs(light[pixel + 1] - value) / range) }
                if y + 1 < size { features[cell + 2] += min(1, abs(light[pixel + size] - value) / range) }
            }
        }
        return features.map { $0 / Double(perCell * perCell) }
    }

    static func distance(_ source: [Double], _ candidate: [Double]) -> Double {
        zip(source, candidate).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(featureCount)
    }
}
