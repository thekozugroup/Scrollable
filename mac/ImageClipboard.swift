import AppKit
import ImageIO
import UniformTypeIdentifiers

@MainActor
enum ImageClipboard {
    /// Preserve the current clipboard until the full-size image is ready.
    static func copy(_ url: URL, to board: NSPasteboard = .general) async throws -> Bool {
        let previous = board.changeCount
        let data = try await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let pixels = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let orientation = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])?[kCGImagePropertyOrientation] as? Int ?? 1
            if orientation == 1, CGImageSourceGetType(source) as String? == UTType.png.identifier {
                return try Data(contentsOf: url)
            }
            let settings: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                              kCGImageSourceCreateThumbnailWithTransform: true,
                                              kCGImageSourceThumbnailMaxPixelSize: max(pixels.width, pixels.height)]
            let image = orientation == 1 ? pixels : CGImageSourceCreateThumbnailAtIndex(source, 0, settings as CFDictionary)
            let result = NSMutableData()
            guard let image, let dest = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileReadCorruptFile) }
            CGImageDestinationAddImage(dest, image, nil)
            guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileReadCorruptFile) }
            return result as Data
        }.value
        guard !Task.isCancelled, board.changeCount == previous else { return false }
        board.clearContents()
        guard board.setData(data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
        return true
    }

    static func copy(_ url: URL, model: LibraryModel) {
        Task {
            do {
                if try await copy(url) {
                    NotificationCenter.default.post(name: copied, object: model)
                }
            } catch { model.error = "Couldn’t copy the image. \(error.localizedDescription)" }
        }
    }

    static let copied = Notification.Name("ScrollableImageCopied")
}
