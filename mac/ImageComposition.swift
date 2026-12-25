import CoreGraphics
import Foundation

enum ImageSimilarityMode: String, Codable {
    case visual, composition

    var cacheSuffix: String { self == .visual ? "vision-r2-appearance-v2" : "composition-v2-digest" }
}

struct ImageComposition: Codable {
    let fine: [Double]
    let coarse: [Double]
    let aspect: Double

    var isValid: Bool {
        fine.count == 8 * 8 * 3 && coarse.count == 4 * 4 * 3 && (0...1).contains(aspect)
            && fine.allSatisfy { (0...1).contains($0) } && coarse.allSatisfy { (0...1).contains($0) }
    }

    func distance(to other: Self) -> Double {
        0.40 * Self.gridDistance(fine, other.fine) + 0.50 * Self.gridDistance(coarse, other.coarse)
            + 0.10 * min(1, 4 * abs(aspect - other.aspect))
    }

    private static func gridDistance(_ lhs: [Double], _ rhs: [Double]) -> Double {
        var delta = SIMD3<Double>.zero
        var energy = SIMD3<Double>.zero
        for index in stride(from: 0, to: lhs.count, by: 3) {
            let a = SIMD3(lhs[index], lhs[index + 1], lhs[index + 2])
            let b = SIMD3(rhs[index], rhs[index + 1], rhs[index + 2])
            delta += SIMD3(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z))
            energy += a + b
        }
        let count = Double(lhs.count / 3)
        return 0.55 * delta.x / max(energy.x, 0.16 * count)
            + 0.225 * delta.y / max(energy.y, 0.06 * count)
            + 0.225 * delta.z / max(energy.z, 0.06 * count)
    }
}

struct ImageAppearance: Codable {
    let composition: ImageComposition
    let tone: [Double]
    let hues: [Double]
    let texture: [Double]
    let labels: [String]

    var isValid: Bool {
        composition.isValid && tone.count == 8 && hues.count == 12 && texture.count == 5 && labels.count <= 6
            && tone.allSatisfy { (0...1).contains($0) } && hues.allSatisfy { (0...1).contains($0) }
            && texture.allSatisfy { (0...1).contains($0) }
    }

    var brightness: Double {
        tone.enumerated().reduce(0) { $0 + Double($1.offset) * $1.element } / 7
    }
    var chroma: Double { hues.reduce(0, +) }
    var detail: Double { texture[2] }

    struct Differences {
        let palette, composition, texture: Double
        var style: Double { 0.66 * palette + 0.34 * texture }
        var overall: Double { 0.55 * style + 0.45 * composition }
    }

    func differences(from other: Self) -> Differences {
        var running = 0.0
        var toneDistance = 0.0
        for index in tone.indices.dropLast() {
            running += tone[index] - other.tone[index]
            toneDistance += abs(running)
        }
        let hueDistance = zip(hues, other.hues).reduce(0) { $0 + abs($1.0 - $1.1) }
        let chromaDistance = abs(chroma - other.chroma)
        let textureDistance = zip(texture, other.texture).reduce(0) { $0 + abs($1.0 - $1.1) }
        let palette = 0.26 * toneDistance / 7 + 0.30 * hueDistance / 2 + 0.10 * chromaDistance
        return Differences(palette: min(1, palette / 0.66),
                           composition: composition.distance(to: other.composition), texture: textureDistance / 5)
    }

    func styleDistance(to other: Self) -> Double { differences(from: other).style }
    func distance(to other: Self) -> Double { differences(from: other).overall }

    static func make(_ image: CGImage) throws -> Self {
        let size = 64
        let count = size * size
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

        var tone = [Double](repeating: 0, count: 8)
        var hues = [Double](repeating: 0, count: 12)
        var samples: [SIMD3<Double>] = []
        samples.reserveCapacity(count)
        for index in 0..<count {
            let r = Double(pixels[4 * index]) / 255
            let g = Double(pixels[4 * index + 1]) / 255
            let b = Double(pixels[4 * index + 2]) / 255
            let light = 0.213 * r + 0.715 * g + 0.072 * b
            samples.append(SIMD3(light, r - g, b - g))
            let position = min(Double(tone.count - 1), light * Double(tone.count - 1))
            let bin = Int(position)
            let fraction = position - Double(bin)
            tone[bin] += 1 - fraction
            tone[min(bin + 1, tone.count - 1)] += fraction

            let high = max(r, g, b), chroma = high - min(r, g, b)
            if chroma > 0 {
                let hue: Double
                if high == r { hue = (g - b) / chroma }
                else if high == g { hue = (b - r) / chroma + 2 }
                else { hue = (r - g) / chroma + 4 }
                let position = (hue + 6) * 2
                let bin = Int(position)
                let fraction = position - Double(bin)
                hues[bin % hues.count] += chroma * (1 - fraction)
                hues[(bin + 1) % hues.count] += chroma * fraction
            }
        }
        tone = tone.map { $0 / Double(count) }
        hues = hues.map { $0 / Double(count) }

        let light = samples.map { $0.x }.sorted()
        let redGreen = samples.map { $0.y }.sorted()
        let blueGreen = samples.map { $0.z }.sorted()
        let center = SIMD3(light[count / 2], redGreen[count / 2], blueGreen[count / 2])
        func range(_ channel: [Double]) -> Double { channel[count * 95 / 100] - channel[count * 5 / 100] }
        let lightRange = max(0.10, range(light))
        let colorRange = max(0.20, range(redGreen), range(blueGreen))
        func strength(_ difference: SIMD3<Double>, lightScale: Double = 1, colorScale: Double = 1) -> Double {
            max(abs(difference.x) / lightScale, 0.55 * max(abs(difference.y), abs(difference.z)) / colorScale)
        }

        // Share samples across neighboring cells to soften grid boundaries under small shifts.
        let cells = (0..<size).map { coordinate in
            let position = min(7, max(0, (Double(coordinate) + 0.5) / 8 - 0.5))
            let first = Int(position)
            let fraction = position - Double(first)
            return [(index: first, weight: 1 - fraction), (index: min(7, first + 1), weight: fraction)]
        }
        var fine = [Double](repeating: 0, count: 8 * 8 * 3)
        var coarse = [Double](repeating: 0, count: 4 * 4 * 3)
        var edgeX = 0.0, edgeY = 0.0, detail = 0.0, longEdges = 0.0
        for y in 0..<size {
            for x in 0..<size {
                let index = y * size + x
                let sample = samples[index]
                let dx = x + 1 < size ? samples[index + 1] - sample : .zero
                let dy = y + 1 < size ? samples[index + size] - sample : .zero
                let occupancy = min(1, strength(sample - center, lightScale: lightRange, colorScale: colorRange))
                let horizontal = min(1, strength(dx, lightScale: lightRange, colorScale: colorRange))
                let vertical = min(1, strength(dy, lightScale: lightRange, colorScale: colorRange))
                for row in cells[y] {
                    for column in cells[x] {
                        let cell = (row.index * 8 + column.index) * 3
                        let weight = row.weight * column.weight
                        fine[cell] += weight * occupancy
                        fine[cell + 1] += weight * horizontal
                        fine[cell + 2] += weight * vertical
                    }
                }

                let sx = strength(dx), sy = strength(dy)
                edgeX += sx
                edgeY += sy
                detail += min(1, 5 * max(sx, sy))
                if x + 3 < size { longEdges += strength(samples[index + 3] - sample) }
                if y + 3 < size { longEdges += strength(samples[index + 3 * size] - sample) }
            }
        }
        fine = fine.map { $0 / 64 }
        for y in 0..<8 {
            for x in 0..<8 {
                let cell = (y * 8 + x) * 3
                let parent = ((y / 2) * 4 + x / 2) * 3
                for channel in 0..<3 { coarse[parent + channel] += fine[cell + channel] / 4 }
            }
        }
        let aspect = Double(image.width) / (Double(image.width) + Double(image.height))
        let composition = ImageComposition(fine: fine, coarse: coarse, aspect: aspect)
        let edge = (edgeX + edgeY) / Double(count)
        let broadEdge = longEdges / Double(count)
        let density = detail / Double(count)
        let texture = [min(1, 5 * edge), min(1, 4 * broadEdge), density,
                       min(1, edge / max(0.03, broadEdge)),
                       0.5 + 0.5 * (edgeX - edgeY) / max(0.04 * Double(count), edgeX + edgeY)]
        let mean = light.reduce(0, +) / Double(count)
        let chroma = hues.reduce(0, +)
        var labels = [mean > 0.68 ? "light palette" : mean < 0.32 ? "dark palette" : "mid-tone palette",
                      chroma < 0.12 ? "neutral colors" : chroma > 0.45 ? "vibrant colors" : "muted colors"]
        if let hue = hues.indices.max(by: { hues[$0] < hues[$1] }), hues[hue] > 0.08 {
            let names = ["red tones", "yellow tones", "green tones", "cyan tones", "blue tones", "magenta tones"]
            labels.append(names[((hue + 1) / 2) % names.count])
        }
        labels.append(lightRange > 0.48 ? "high contrast" : "soft contrast")
        labels.append(density < 0.15 ? "open space" : density > 0.40 ? "detailed texture" : "soft texture")
        if texture[4] > 0.60 { labels.append("vertical structure") }
        if texture[4] < 0.40 { labels.append("horizontal structure") }
        return Self(composition: composition, tone: tone, hues: hues, texture: texture, labels: labels)
    }
}
