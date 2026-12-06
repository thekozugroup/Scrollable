import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum PreviewError: Error { case invalidArguments, oversized, invalidImage, encoding }

@main
struct PreviewMain {
    static func main() async {
        do {
            if CommandLine.arguments.count == 5, CommandLine.arguments[1] == "--extract-text" {
                let kind = CommandLine.arguments[2]
                guard ["pdf", "image", "file"].contains(kind),
                      let timeout = Int(CommandLine.arguments[4]), (1...10_000).contains(timeout) else {
                    throw PreviewError.invalidArguments
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(timeout)) { _exit(1) }
                let file = URL(fileURLWithPath: CommandLine.arguments[3])
                let attributes = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard attributes.isRegularFile == true, let size = attributes.fileSize,
                      size <= 256 * 1024 * 1024 else { throw PreviewError.oversized }
                let fields = try await ContentExtraction.fields(for: file, forcedKind: kind == "file" ? nil : kind)
                if let text = fields["body"] as? String {
                    let bytes = text.utf8
                    var end = bytes.index(bytes.startIndex, offsetBy: ContentExtraction.byteLimit, limitedBy: bytes.endIndex)
                        ?? bytes.endIndex
                    while end < bytes.endIndex && bytes[end] & 0xC0 == 0x80 { bytes.formIndex(before: &end) }
                    try FileHandle.standardOutput.write(contentsOf: Data(bytes[..<end]))
                }
                return
            }
            guard (2...3).contains(CommandLine.arguments.count), let size = Int(CommandLine.arguments[1]), (128...4096).contains(size), CommandLine.arguments.count == 2 || CommandLine.arguments[2] == "--png" else { throw PreviewError.invalidArguments }
            let input = FileHandle.standardInput
            var data = Data()
            let limit = 64 * 1024 * 1024
            while let chunk = try input.read(upToCount: min(65536, limit + 1 - data.count)), !chunk.isEmpty {
                data.append(chunk)
                if data.count > limit { throw PreviewError.oversized }
            }
            let image: CGImage
            let outputType: CFString
            if data.starts(with: Data("%PDF-".utf8)) {
                guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
                      let page = document.page(at: 1) else { throw PreviewError.invalidImage }
                let bounds = page.getBoxRect(.cropBox).standardized
                guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0,
                      bounds.width <= 32768, bounds.height <= 32768 else { throw PreviewError.invalidImage }
                let rotation = ((page.rotationAngle % 360) + 360) % 360
                let rotated = rotation == 90 || rotation == 270
                let sourceWidth = rotated ? bounds.height : bounds.width
                let sourceHeight = rotated ? bounds.width : bounds.height
                let scale = min(1, CGFloat(size) / max(sourceWidth, sourceHeight))
                let width = max(1, Int((sourceWidth * scale).rounded()))
                let height = max(1, Int((sourceHeight * scale).rounded()))
                guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw PreviewError.invalidImage }
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(x: 0, y: 0, width: width, height: height), rotate: 0, preserveAspectRatio: true))
                context.drawPDFPage(page)
                guard let rendered = context.makeImage() else { throw PreviewError.invalidImage }
                image = rendered
                outputType = UTType.png.identifier as CFString
            } else {
                guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                      CGImageSourceGetCount(source) > 0,
                      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                      let width = properties[kCGImagePropertyPixelWidth] as? Int,
                      let height = properties[kCGImagePropertyPixelHeight] as? Int,
                      width > 0, height > 0, width <= 32768, height <= 32768,
                      width <= 100_000_000 / height else { throw PreviewError.invalidImage }
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                               kCGImageSourceCreateThumbnailWithTransform: true,
                                               kCGImageSourceThumbnailMaxPixelSize: size,
                                               kCGImageSourceShouldCacheImmediately: true]
                guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw PreviewError.invalidImage }
                image = thumbnail
                outputType = (CommandLine.arguments.count == 3 ? UTType.png.identifier : UTType.jpeg.identifier) as CFString
            }
            let result = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(result, outputType, 1, nil) else { throw PreviewError.encoding }
            // Match the measured JPEG preview output from Resurf build 144.
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
            guard CGImageDestinationFinalize(destination), result.length <= 8 * 1024 * 1024 else { throw PreviewError.encoding }
            try FileHandle.standardOutput.write(contentsOf: result as Data)
        } catch {
            FileHandle.standardError.write(Data("Media helper failed: \(error)\n".utf8))
            exit(1)
        }
    }
}
