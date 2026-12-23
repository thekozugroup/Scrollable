import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

@main
enum ImageStyleRelevance {
    private struct Card {
        let style: Int
        let subject: Int
        let variant: Int
        let observation: VNFeaturePrintObservation
        let appearance: ImageAppearance
        let palette: [Double]
    }

    static func main() throws {
        try checkControlledDifferences()
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stress = CommandLine.arguments.contains("--stress")
        let cards = try (0..<3).flatMap { style in
            try (0..<4).map { subject in
                let variant = stress ? 0 : (style + subject) % 2
                let image = render(style: style, subject: subject, variant: variant, stress: stress)
                let url = directory.appendingPathComponent("style-\(style)-subject-\(subject).png")
                let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
                CGImageDestinationAddImage(writer, image, nil)
                precondition(CGImageDestinationFinalize(writer))
                let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
                let thumbnail = VisualFeaturePrint.thumbnail(source)!
                let observation = try VisualFeaturePrint.observation(thumbnail)
                return Card(style: style, subject: subject, variant: variant, observation: observation,
                            appearance: try ImageAppearance.make(thumbnail), palette: measurePalette(thumbnail))
            }
        }

        func report(_ name: String, anchors: [Card], gallery: [Card], distance: (Card, Card) throws -> Double) throws
            -> (sameStyleFirst: Int, oppositePaletteFirst: Int) {
            var first = 0, hits = 0, subjectFirst = 0, oppositePaletteFirst = 0
            var ndcg = 0.0
            for anchor in anchors {
                let others = gallery.filter { $0.style != anchor.style || $0.subject != anchor.subject }
                let ranked = try others.map { ($0, try distance(anchor, $0)) }
                    .sorted { lhs, rhs in
                        if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                        return (lhs.0.style, lhs.0.subject) < (rhs.0.style, rhs.0.subject)
                    }.prefix(3).map(\.0)
                precondition(ranked.count == 3)
                first += ranked[0].style == anchor.style ? 1 : 0
                subjectFirst += ranked[0].subject == anchor.subject ? 1 : 0
                oppositePaletteFirst += ranked[0].style == anchor.style && ranked[0].variant != anchor.variant ? 1 : 0
                let relevant = others.filter { $0.style == anchor.style }.count
                var gain = 0.0
                for (rank, item) in ranked.enumerated() where item.style == anchor.style {
                    hits += 1
                    gain += 1 / log2(Double(rank + 2))
                }
                let ideal = (0..<min(relevant, 3)).reduce(0.0) { $0 + 1 / log2(Double($1 + 2)) }
                ndcg += gain / ideal
                if CommandLine.arguments.contains("--ranks") {
                    print("\(name) \(anchor.style)/\(anchor.subject): " + ranked.map { "\($0.style)/\($0.subject)" }.joined(separator: " "))
                }
            }
            print("\(name): same style first \(first)/\(anchors.count), same subject first \(subjectFirst)/\(anchors.count), top 3 style hits \(hits), opposite palette style first \(oppositePaletteFirst)/\(anchors.count), nDCG@3 \(String(format: "%.3f", ndcg / Double(anchors.count)))")
            return (first, oppositePaletteFirst)
        }
        let development = cards.filter { $0.subject < 2 }
        let heldOut = cards.filter { $0.subject >= 2 }
        for (split, anchors, gallery) in [("Development", development, development), ("Held-out", heldOut, cards)] {
            if split == "Held-out", CommandLine.arguments.contains("--development-only") { continue }
            _ = try report("\(split) Vision", anchors: anchors, gallery: gallery) {
                try VisualFeaturePrint.distance($0.observation, $1.observation)
            }
            _ = try report("\(split) palette", anchors: anchors, gallery: gallery) { difference($0.palette, $1.palette) }
            let geometry = try report("\(split) composition", anchors: anchors, gallery: gallery) {
                $0.appearance.composition.distance(to: $1.appearance.composition)
            }
            _ = try report("\(split) visual + appearance", anchors: anchors, gallery: gallery) {
                let vision = try VisualFeaturePrint.distance($0.observation, $1.observation)
                return ImageComparisonFeature.visualDistance($0.appearance.distance(to: $1.appearance), vision: vision)
            }
            if split == "Held-out" {
                precondition(geometry.sameStyleFirst == anchors.count, "Composition lost a held-out layout match")
                if !stress {
                    precondition(geometry.oppositePaletteFirst == anchors.count,
                                 "Composition lost a held-out match across palettes")
                }
            }
        }
    }

    private static func checkControlledDifferences() throws {
        let black = CGColor(gray: 0.08, alpha: 1)
        let white = CGColor(gray: 0.92, alpha: 1)
        let red = CGColor(red: 0.80, green: 0.12, blue: 0.12, alpha: 1)
        let green = CGColor(red: 0.12, green: 0.323, blue: 0.12, alpha: 1)
        let blue = CGColor(red: 0.12, green: 0.22, blue: 0.80, alpha: 1)
        let canvas = CGRect(x: 0, y: 0, width: 64, height: 64)
        func make(_ paper: CGColor, _ ink: CGColor, _ marks: [CGRect]) throws -> ImageAppearance {
            let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.setFillColor(paper)
            context.fill(canvas)
            context.setFillColor(ink)
            for mark in marks { context.fill(mark) }
            let appearance = try ImageAppearance.make(context.makeImage()!)
            precondition(appearance.isValid && appearance.distance(to: appearance) == 0)
            return appearance
        }

        let left = CGRect(x: 8, y: 12, width: 20, height: 32)
        let right = left.offsetBy(dx: 28, dy: 0)
        let reference = try make(white, black, [left])
        let moved = try make(white, black, [right])
        let nudged = try make(white, black, [left.offsetBy(dx: 3, dy: 2)])
        let inverted = try make(black, white, [left])
        let layout = reference.composition
        let relocation = layout.distance(to: moved.composition)
        precondition(relocation > 0.20 && relocation == moved.composition.distance(to: layout))
        precondition(layout.distance(to: nudged.composition) < relocation / 2)
        precondition(layout.distance(to: inverted.composition) < relocation / 4)
        precondition(reference.distance(to: nudged) < reference.distance(to: moved))
        precondition(ImageComparisonFeature.visualDistance(reference.distance(to: nudged), vision: 0.21)
                     < ImageComparisonFeature.visualDistance(reference.distance(to: moved), vision: 0.20))

        let isoluminant = try make(red, green, [left])
        let isoluminantMoved = try make(red, green, [right])
        precondition(isoluminant.composition.distance(to: isoluminantMoved.composition) > 0.15)

        let warm = try make(red, white, [left])
        let warmMoved = try make(red, white, [right])
        let cool = try make(blue, white, [left])
        precondition(warm.styleDistance(to: warmMoved) < warm.styleDistance(to: cool))
        let warmNudged = try make(red, white, [left.offsetBy(dx: 2, dy: 0)])
        precondition(warm.distance(to: warmNudged) < warm.distance(to: cool))

        let stripes = stride(from: 0, to: 64, by: 8).map { CGRect(x: $0, y: 0, width: 4, height: 64) }
        let vertical = try make(white, black, stripes)
        let horizontal = try make(white, black, stripes.map {
            CGRect(x: $0.minY, y: $0.minX, width: $0.height, height: $0.width)
        })
        let shifted = try make(white, black, stripes.map { $0.offsetBy(dx: 1, dy: 0) })
        precondition(vertical.styleDistance(to: shifted) < vertical.styleDistance(to: horizontal))
    }

    private static func difference(_ left: [Double], _ right: [Double]) -> Double {
        zip(left, right).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(left.count)
    }

    private static func measurePalette(_ image: CGImage) -> [Double] {
        let size = 64
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                                space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        var palette = [Double](repeating: 0, count: 24)
        for index in 0..<(size * size) {
            let r = Double(pixels[4 * index]) / 255
            let g = Double(pixels[4 * index + 1]) / 255
            let b = Double(pixels[4 * index + 2]) / 255
            for (channel, value) in [r, g, b].enumerated() {
                palette[8 * channel + min(7, Int(value * 8))] += 1 / Double(size * size)
            }
        }
        return palette
    }

    private static func render(style: Int, subject: Int, variant: Int, stress: Bool) -> CGImage {
        let context = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let light = CGColor(red: 0.97, green: 0.93, blue: 0.84, alpha: 1)
        let dark = CGColor(red: 0.12, green: 0.22, blue: 0.45, alpha: 1)
        let ink = variant == 0 ? dark : light
        let paper = variant == 0 ? light : dark
        let subjects = ["CERAMICS", "CYCLING", "CITRUS", "FIELD NOTES"]
        let marks = ["VESSEL", "WHEEL", "GROVE", "TRAIL"]

        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: CGColor = ink) {
            context.setFillColor(color)
            context.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        func text(_ value: String, font: String, size: CGFloat, x: CGFloat, y: CGFloat, color: CGColor = ink) {
            let attributes: [NSAttributedString.Key: Any] = [
                .init(kCTFontAttributeName as String): CTFontCreateWithName(font as CFString, size, nil),
                .init(kCTForegroundColorAttributeName as String): color,
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: attributes))
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
        func mark(x: CGFloat, y: CGFloat, scale: CGFloat, reversed: Bool = false) {
            context.saveGState()
            context.translateBy(x: x, y: y)
            context.scaleBy(x: scale, y: scale)
            context.setStrokeColor(reversed ? paper : ink)
            context.setFillColor(reversed ? paper : ink)
            context.setLineWidth(3)
            let box = CGRect(x: 0, y: 0, width: 72, height: 56)
            switch subject {
            case 0:
                context.move(to: CGPoint(x: 10, y: 52)); context.addQuadCurve(to: CGPoint(x: 36, y: 3), control: CGPoint(x: 12, y: 5))
                context.addQuadCurve(to: CGPoint(x: 62, y: 52), control: CGPoint(x: 58, y: 5)); context.closePath(); context.strokePath()
            case 1:
                context.strokeEllipse(in: box.insetBy(dx: 10, dy: 2))
                context.move(to: CGPoint(x: 36, y: 2)); context.addLine(to: CGPoint(x: 36, y: 54)); context.strokePath()
                context.move(to: CGPoint(x: 10, y: 28)); context.addLine(to: CGPoint(x: 62, y: 28)); context.strokePath()
            case 2:
                context.fillEllipse(in: box.insetBy(dx: 9, dy: 2))
                context.setFillColor(reversed ? ink : paper); context.fillEllipse(in: CGRect(x: 21, y: 13, width: 30, height: 30))
            default:
                context.move(to: CGPoint(x: 3, y: 8)); context.addLines(between: [CGPoint(x: 3, y: 8), CGPoint(x: 26, y: 51), CGPoint(x: 41, y: 28), CGPoint(x: 57, y: 42), CGPoint(x: 69, y: 8)]); context.strokePath()
            }
            context.restoreGState()
        }

        rect(0, 0, 400, 300, paper)
        if stress && subject >= 2 {
            context.translateBy(x: subject == 2 ? 16 : 8, y: subject == 2 ? -12 : 18)
            context.scaleBy(x: subject == 2 ? 0.92 : 0.97, y: subject == 2 ? 1.04 : 0.90)
        }
        switch style {
        case 0:
            rect(28, 248, 344, 1)
            rect(28, 50, 344, 1)
            text("EDITIONS     /     04", font: "Georgia", size: 12, x: 29, y: 263)
            text(subjects[subject], font: "Georgia", size: 38, x: 32, y: 180)
            text("A quiet study in form.", font: "Georgia-Italic", size: 15, x: 34, y: 150)
            mark(x: 260, y: 65, scale: 1.3)
            text(marks[subject], font: "Georgia", size: 13, x: 30, y: 29)
        case 1:
            rect(0, 184, 400, 116, ink)
            rect(225, 0, 175, 184, ink)
            text(subjects[subject], font: "HelveticaNeue-Bold", size: 44, x: 15, y: 225, color: paper)
            for offset in stride(from: 24, to: 182, by: 15) { rect(offset, 73, 7, 81) }
            mark(x: 264, y: 51, scale: 1.1, reversed: true)
            text(marks[subject], font: "HelveticaNeue-Bold", size: 17, x: 20, y: 36)
        default:
            for x in stride(from: 16, to: 390, by: 24) { rect(x, 35, 1, 241) }
            for y in stride(from: 36, to: 280, by: 24) { rect(16, y, 367, 1) }
            rect(19, 218, 365, 47, paper)
            rect(50, 61, 205, 143, paper)
            rect(263, 86, 119, 114, paper)
            text(subjects[subject], font: "Menlo-Bold", size: 26, x: 29, y: 231)
            mark(x: 100, y: 79, scale: 1.65)
            for row in 0..<4 {
                text("0\(row + 1) : \(marks[subject])", font: "Menlo", size: 9, x: 271, y: CGFloat(176 - 21 * row))
            }
            text("INDEX / \(subject + 1)", font: "Menlo", size: 12, x: 19, y: 16)
        }
        return context.makeImage()!
    }
}
