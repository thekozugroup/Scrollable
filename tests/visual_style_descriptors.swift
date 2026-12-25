import CoreGraphics
import Foundation

@main
struct VisualStyleDescriptorTests {
    static func image(_ background: CGFloat, stripes: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 256,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(gray: background, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        if stripes {
            context.setFillColor(gray: 0, alpha: 1)
            for x in stride(from: 0, to: 64, by: 4) {
                context.fill(CGRect(x: x, y: 0, width: 2, height: 64))
            }
        }
        return context.makeImage()!
    }

    static func main() throws {
        let light = try ImageAppearance.make(image(0.9))
        let anotherLight = try ImageAppearance.make(image(0.85))
        let dark = try ImageAppearance.make(image(0.1))
        let striped = try ImageAppearance.make(image(0.9, stripes: true))
        precondition(light.labels.contains("light palette"))
        precondition(light.labels.contains("open space"))
        precondition(dark.labels.contains("dark palette"))
        precondition(striped.labels.contains("vertical structure"))
        precondition(light.distance(to: anotherLight) < light.distance(to: dark))
        precondition(light.distance(to: light) == 0)
        precondition(light.brightness > dark.brightness && light.chroma < 0.01)
        precondition(striped.detail > light.detail)
        precondition(light.differences(from: dark).palette > light.differences(from: anotherLight).palette)
        print("Visual style descriptors passed")
    }
}
