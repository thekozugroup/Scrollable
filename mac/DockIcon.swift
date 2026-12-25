import AppKit
import CoreImage.CIFilterBuiltins

@MainActor
enum DockIcon: String, CaseIterable {
    static let preference = "appearance.dockIcon"
    case blue = "Blue", orange = "Orange", black = "Black"

    var title: String {
        switch self {
        case .blue: return "Original"
        case .orange: return "Tinted"
        case .black: return "Graphite"
        }
    }

    static let brand = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) } ?? NSApp.applicationIconImage ?? NSImage()

    private static let variants: [Self: NSImage] = {
        guard let bitmap = brand.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [:] }
        let input = CIImage(cgImage: bitmap)
        let hue = CIFilter.hueAdjust()
        hue.inputImage = input
        hue.angle = 2.6
        let warm = CIFilter.colorControls()
        warm.inputImage = hue.outputImage
        warm.saturation = 1.25
        warm.brightness = 0.05
        let monochrome = CIFilter.colorControls()
        monochrome.inputImage = input
        monochrome.saturation = 0
        let context = CIContext()
        return [Self.orange: warm.outputImage, Self.black: monochrome.outputImage].compactMapValues { output in
            guard let output, let bitmap = context.createCGImage(output, from: input.extent) else { return nil }
            return NSImage(cgImage: bitmap, size: brand.size)
        }
    }()

    var image: NSImage { self == .blue ? Self.brand : Self.variants[self] ?? Self.brand }

    func apply() { NSApp.applicationIconImage = self == .blue ? nil : image }
}
