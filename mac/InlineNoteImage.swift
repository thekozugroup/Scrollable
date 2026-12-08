import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

enum InlineNoteImage {
    static let kind = "note_inline_image"
    static let maxBytes = 20 * 1024 * 1024
    static let maxPixels = 16 * 1024 * 1024

    enum Width: String, CaseIterable {
        case small, medium, full

        var fraction: CGFloat {
            switch self {
            case .small: 0.34
            case .medium: 0.65
            case .full: 1
            }
        }

        var marker: String { "![Pasted image](scrollable-inline:note-image-\(rawValue))" }
    }

    static func width(for line: String) -> Width? {
        if line == "![Pasted image](scrollable-inline:note-image)" { return .full }
        return Width.allCases.first { $0.marker == line }
    }

    static func hasMarker(_ body: String) -> Bool {
        body.split(whereSeparator: \.isNewline).contains { width(for: String($0)) != nil }
    }

    static func path(in capture: Capture) -> URL? {
        capture.attachments?.first { $0.kind == kind }?.fileURL
    }

    static func managedData(_ url: URL, vault: URL, limit: Int = maxBytes) -> Data? {
        let canonicalVault = vault.resolvingSymlinksInPath()
        let managed = canonicalVault.appendingPathComponent("files", isDirectory: true)
        guard url.isFileURL, url.deletingLastPathComponent().standardizedFileURL.path == managed.path else { return nil }
        let name = url.lastPathComponent
        guard !name.isEmpty && name != "." && name != ".." && !name.contains("/") else { return nil }
        let directory = open(managed.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { return nil }
        defer { close(directory) }
        return regularData(openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC), limit: limit)
    }

    static func regularData(_ url: URL) -> Data? {
        guard url.isFileURL else { return nil }
        return regularData(open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC))
    }

    private static func regularData(_ descriptor: Int32, limit: Int = maxBytes) -> Data? {
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_size <= limit,
              let bytes = try? file.read(upToCount: limit + 1), bytes.count <= limit else { return nil }
        return bytes
    }

    static func raster(_ data: Data) -> CGImage? {
        guard !data.isEmpty, data.count <= maxBytes,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source),
              [UTType.png.identifier, UTType.jpeg.identifier, UTType.tiff.identifier, UTType.heic.identifier].contains(type as String),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, let height = info[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maxPixels / height else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
        ] as CFDictionary)
    }

    static func png(_ data: Data) -> Data? {
        guard let image = raster(data) else { return nil }
        return png(image)
    }

    static func png(_ image: CGImage) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination), output.length <= maxBytes else { return nil }
        return output as Data
    }
}
