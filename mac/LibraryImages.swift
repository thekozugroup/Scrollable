import Darwin
import Foundation
import ImageIO

actor LibraryImages {
    static let shared = LibraryImages()
    static let thumbnailLimit = 640
    private static let thumbnailSizes = [128, 256, 384, 512, thumbnailLimit]

    struct Version: Hashable {
        let device: dev_t
        let inode: ino_t
        let bytes: off_t
        let modified: Int
        let modifiedNanos: Int
        let changed: Int
        let changedNanos: Int

        init?(path: String) {
            var info = stat()
            guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
            device = info.st_dev
            inode = info.st_ino
            bytes = info.st_size
            modified = info.st_mtimespec.tv_sec
            modifiedNanos = info.st_mtimespec.tv_nsec
            changed = info.st_ctimespec.tv_sec
            changedNanos = info.st_ctimespec.tv_nsec
        }
    }

    struct Metadata: Equatable {
        let version: Version
        let aspect: CGFloat?
    }

    private final class MetadataBox {
        let value: Metadata
        init(_ value: Metadata) { self.value = value }
    }

    private final class ThumbnailBox {
        let version: Version
        let image: CGImage
        init(_ version: Version, _ image: CGImage) { self.version = version; self.image = image }
    }

    private let properties = NSCache<NSString, MetadataBox>()
    private let thumbnails = NSCache<NSString, ThumbnailBox>()

    init() {
        properties.countLimit = 4096
        thumbnails.countLimit = 384
        thumbnails.totalCostLimit = 128 * 1024 * 1024
    }

    func metadata(for path: String) -> Metadata? {
        guard !Task.isCancelled, let version = Version(path: path) else { return nil }
        let key = path as NSString
        if let cached = properties.object(forKey: key)?.value, cached.version == version { return cached }
        let source = Self.source(path)
        let tags = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
        let aspect: CGFloat?
        if let width = tags?[kCGImagePropertyPixelWidth] as? NSNumber,
           let height = tags?[kCGImagePropertyPixelHeight] as? NSNumber,
           width.doubleValue > 0, height.doubleValue > 0 {
            let orientation = (tags?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
            let ratio = width.doubleValue / height.doubleValue
            aspect = CGFloat((5...8).contains(orientation) ? 1 / ratio : ratio)
        } else {
            aspect = nil
        }
        guard Version(path: path) == version else { return nil }
        let value = Metadata(version: version, aspect: aspect)
        properties.setObject(MetadataBox(value), forKey: key)
        return value
    }

    static func thumbnailSize(for pixels: CGFloat) -> Int {
        guard pixels.isFinite, pixels > 0 else { return thumbnailLimit }
        return thumbnailSizes.first { CGFloat($0) >= pixels } ?? thumbnailLimit
    }

    func thumbnail(for path: String, pixelSize: Int = thumbnailLimit) -> CGImage? {
        guard !Task.isCancelled, let version = Version(path: path) else { return nil }
        let size = Self.thumbnailSize(for: CGFloat(pixelSize))
        func key(_ size: Int) -> NSString { "\(size)\u{0}\(path)" as NSString }
        // Reuse stops at twice the target because a much larger image can alias when drawn small.
        for cachedSize in Self.thumbnailSizes where (size...size * 2).contains(cachedSize) {
            if let cached = thumbnails.object(forKey: key(cachedSize)), cached.version == version { return cached.image }
        }
        guard let source = Self.source(path),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: size,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary),
              Version(path: path) == version
        else { return nil }
        thumbnails.setObject(ThumbnailBox(version, image), forKey: key(size), cost: image.bytesPerRow * image.height)
        return image
    }

    private static func source(_ path: String) -> CGImageSource? {
        CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, [
            kCGImageSourceShouldCache: false
        ] as CFDictionary)
    }
}
