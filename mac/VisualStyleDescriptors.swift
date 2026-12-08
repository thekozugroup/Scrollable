import CoreGraphics
import Foundation

struct VisualStyleDescriptors: Codable {
    let values: [Double]
    let labels: [String]

    static func make(_ image: CGImage) throws -> Self {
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

        var hues = [Double](repeating: 0, count: 6)
        var lights = [Double](repeating: 0, count: size * size)
        var saturation = 0.0
        for i in lights.indices {
            let r = Double(pixels[i * 4]) / 255
            let g = Double(pixels[i * 4 + 1]) / 255
            let b = Double(pixels[i * 4 + 2]) / 255
            let maximum = max(r, g, b), minimum = min(r, g, b), delta = maximum - minimum
            lights[i] = 0.213 * r + 0.715 * g + 0.072 * b
            let chroma = maximum > 0 ? delta / maximum : 0
            saturation += chroma
            if delta > 0.05 && chroma > 0.12 {
                var hue: Double
                if maximum == r { hue = (g - b) / delta }
                else if maximum == g { hue = (b - r) / delta + 2 }
                else { hue = (r - g) / delta + 4 }
                if hue < 0 { hue += 6 }
                hues[min(5, Int(hue))] += 1
            }
        }
        let count = Double(lights.count)
        let mean = lights.reduce(0, +) / count
        let contrast = sqrt(lights.reduce(0) { $0 + pow($1 - mean, 2) } / count)
        var horizontal = 0.0, vertical = 0.0, quiet = 0.0
        for y in 0..<(size - 1) {
            for x in 0..<(size - 1) {
                let i = y * size + x
                let dx = abs(lights[i] - lights[i + 1]), dy = abs(lights[i] - lights[i + size])
                horizontal += dx; vertical += dy
                if dx + dy < 0.04 { quiet += 1 }
            }
        }
        let edges = Double((size - 1) * (size - 1))
        horizontal /= edges; vertical /= edges; quiet /= edges
        let sat = saturation / count
        hues = hues.map { $0 / count }
        let values = hues + [mean, sat, contrast * 2, min(1, horizontal * 4), min(1, vertical * 4), quiet]
        var labels: [String] = []
        labels.append(mean > 0.68 ? "light palette" : mean < 0.32 ? "dark palette" : "mid-tone palette")
        labels.append(sat < 0.18 ? "neutral colors" : sat > 0.55 ? "vibrant colors" : "muted colors")
        if sat >= 0.18, let dominant = hues.indices.max(by: { hues[$0] < hues[$1] }), hues[dominant] > 0.15 {
            labels.append(["red tones", "yellow tones", "green tones", "cyan tones", "blue tones", "magenta tones"][dominant])
        }
        labels.append(contrast > 0.24 ? "high contrast" : "soft contrast")
        labels.append(quiet > 0.72 ? "open space" : (horizontal + vertical > 0.16 ? "detailed texture" : "soft texture"))
        if horizontal > vertical * 1.4 && horizontal > 0.025 { labels.append("vertical structure") }
        if vertical > horizontal * 1.4 && vertical > 0.025 { labels.append("horizontal structure") }
        return Self(values: values, labels: labels)
    }

    func distance(to other: Self) -> Double {
        guard values.count == 12, other.values.count == values.count else { return 1 }
        return zip(values, other.values).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(values.count)
    }
}
