import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct LibraryWallFixtures {
    static func main() async throws {
        let first = LibraryWallGeometry.keyboardZoomPercent(from: 100, increasing: true)
        let second = LibraryWallGeometry.keyboardZoomPercent(from: first, increasing: true)
        let back = LibraryWallGeometry.keyboardZoomPercent(from: second, increasing: false)
        precondition(abs(first - 112) < 0.000001)
        precondition(abs(second - 125.44) < 0.000001)
        precondition(abs(back - first) < 0.000001)
        precondition(LibraryWallGeometry.keyboardZoomPercent(from: 61, increasing: false) == 61)
        precondition(LibraryWallGeometry.keyboardZoomPercent(from: 219, increasing: true) == 219)
        precondition(LibraryWallGeometry.tilePercent(for: LibraryWallGeometry.tileSize(for: 30)) == 60)
        precondition(LibraryWallGeometry.tilePercent(for: LibraryWallGeometry.tileSize(for: 250)) == 220)

        precondition(LibraryWallGeometry.listRowHeight(compact: false) == 76)
        precondition(LibraryWallGeometry.listRowHeight(compact: true) == 44)
        precondition(LibraryWallGeometry.listPreviewSize(compact: false) == CGSize(width: 40, height: 30))
        precondition(LibraryWallGeometry.listPreviewSize(compact: true) == CGSize(width: 16, height: 12))

        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let images = LibraryImages()
        let samples = [(1800, 600, 1), (600, 1800, 1), (800, 800, 1), (1800, 600, 6), (1800, 600, 5)]
        var aspects: [CGFloat] = []
        for (index, sample) in samples.enumerated() {
            let path = directory.appendingPathComponent("sample-\(index).jpg")
            write(path, width: sample.0, height: sample.1, orientation: sample.2)
            let expected = index == 0 ? 3.0 : index == 2 ? 1.0 : 1.0 / 3.0
            let metadata = await images.metadata(for: path.path)
            let ratio = metadata!.aspect!
            precondition(abs(ratio - expected) < 0.001)
            aspects.append(ratio)
            let thumb = await images.thumbnail(for: path.path)!
            precondition(max(thumb.width, thumb.height) <= LibraryImages.thumbnailLimit)
            precondition(abs(Double(thumb.width) / Double(thumb.height) - expected) < 0.02)
            let cached = await images.thumbnail(for: path.path)!
            precondition(thumb === cached)
            let small = await images.thumbnail(for: path.path, pixelSize: 80)!
            let sameSize = await images.thumbnail(for: path.path, pixelSize: 100)!
            precondition(max(small.width, small.height) == 128 && small === sameSize)
        }

        let replaced = directory.appendingPathComponent("sample-0.jpg")
        let original = await images.metadata(for: replaced.path)
        let previousThumbnail = await images.thumbnail(for: replaced.path)!
        try FileManager.default.removeItem(at: replaced)
        write(replaced, width: 900, height: 900, orientation: 1)
        let updated = await images.metadata(for: replaced.path)
        precondition(updated?.version != original?.version && updated?.aspect == 1)
        let replacement = await images.thumbnail(for: replaced.path)!
        precondition(replacement !== previousThumbnail && replacement.width == replacement.height)
        try FileManager.default.removeItem(at: replaced)
        let missing = await images.thumbnail(for: replaced.path)
        precondition(missing == nil)

        let shared = directory.appendingPathComponent("reuse.jpg")
        write(shared, width: 1800, height: 600, orientation: 6)
        let reuse = LibraryImages()
        let large = await reuse.thumbnail(for: shared.path, pixelSize: 512)!
        for target in [512, 384, 256] {
            let reused = await reuse.thumbnail(for: shared.path, pixelSize: target)!
            precondition(reused === large && reused.height == 512 && reused.width < reused.height)
        }
        let tiny = await reuse.thumbnail(for: shared.path, pixelSize: 128)!
        precondition(tiny.height == 128 && tiny.width < tiny.height)
        let full = await reuse.thumbnail(for: shared.path)!
        precondition(full.height == LibraryImages.thumbnailLimit)

        try FileManager.default.removeItem(at: shared)
        write(shared, width: 900, height: 900, orientation: 1)
        let rewritten = await reuse.thumbnail(for: shared.path, pixelSize: 384)!
        precondition(rewritten.width == 384 && rewritten.height == 384)

        let untouched = LibraryImages()
        let cancelled = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await untouched.thumbnail(for: shared.path, pixelSize: 512)
        }.value
        precondition(cancelled == nil)
        // A 512 image here would mean the cancelled request had decoded and cached it.
        let afterCancel = await untouched.thumbnail(for: shared.path, pixelSize: 384)!
        precondition(afterCancel.height == 384)

        for width in [CGFloat(105), 320, 640, 1100] {
            for gap in [CGFloat(4), 32, 44] {
                for justified in [false, true] {
                    let frames = LibraryWallGeometry.frames(
                        width: width, tileSize: 155, gap: gap, justified: justified, aspects: aspects
                    ) { index, width in width / aspects[index] + CGFloat(index % 2) * 28 }
                    precondition(frames.count == aspects.count)
                    for (index, frame) in frames.enumerated() {
                        precondition(frame.width > 0 && frame.height > 0 && frame.maxX <= width + 0.001)
                        for other in frames.prefix(index) {
                            let dx = max(other.minX - frame.maxX, frame.minX - other.maxX)
                            let dy = max(other.minY - frame.maxY, frame.minY - other.maxY)
                            precondition(max(dx, dy) + 0.001 >= gap)
                        }
                    }
                }
            }
        }
        let row = LibraryWallGeometry.frames(width: 700, tileSize: 155, gap: 20, justified: true,
                                             aspects: [3, 1, 0.5]) { i, w in w / [3, 1, 0.5][i] }
        precondition(row[0].minY == row[1].minY && abs(row[1].maxX - 700) < 0.001)
        precondition(row[2].minY > row[1].maxY && row[2].width == 110)
        let masonry = LibraryWallGeometry.frames(width: 460, tileSize: 155, gap: 20, justified: false,
                                                 aspects: [3, 0.5, 1]) { i, w in w / [3, 0.5, 1][i] }
        precondition(masonry[2].minX == masonry[0].minX && abs(masonry[2].minY - masonry[0].maxY - 20) < 0.001)
        precondition(LibraryWallGeometry.ViewportIndex(masonry).visibleIndices(y: 100..<110) == [1, 2])
        precondition(LibraryWallGeometry.ViewportIndex(row).visibleIndices(y: 220..<250) == [2])
        // Compare the scroll index with an exhaustive scan, including block boundaries and tall earlier tiles.
        for count in [0, 1, 31, 32, 33, 64, 513, 12_000] {
            let ratios: [CGFloat] = (0..<count).map { $0 == 1 ? 0.015 : CGFloat(1 + $0 % 18) / 5 }
            for justified in [false, true] {
                let frames = LibraryWallGeometry.frames(width: 980, tileSize: 143, gap: 16,
                                                        justified: justified, aspects: ratios) { i, w in
                    w / ratios[i] + (i.isMultiple(of: 2) ? 36 : 0)
                }
                let layout = LibraryWallGeometry.ViewportIndex(frames)
                precondition(layout.height == (frames.map(\.maxY).max() ?? 0))
                let edges = frames.prefix(35).map(\.minY) + [-500, 0, layout.height, layout.height + 1]
                for start in edges {
                    let window = start..<(start + 800)
                    let expected = frames.indices.filter { frames[$0].maxY >= start && frames[$0].minY <= window.upperBound }
                    precondition(layout.visibleIndices(y: window) == expected)
                }
            }
        }

        let grid = LibraryWallGeometry.gridColumns(containerWidth: 1056, scale: 100, gap: 32)
        precondition(grid.count == 4 && grid.width == 224)
        let sixImages: [CGFloat] = [1.75, 2 / 3, 1.275, 1, 0.6, 2]
        for (width, firstRow) in [(CGFloat(992), 4), (CGFloat(742), 3)] {
            func frames(justified: Bool) -> [CGRect] {
                LibraryWallGeometry.frames(
                    width: width, tileSize: 155, gap: 32, justified: justified, aspects: sixImages
                ) { index, width in width / sixImages[index] }
            }
            let columns = frames(justified: false)
            let rows = frames(justified: true)
            precondition(columns.filter { $0.minY == 0 }.count == firstRow)
            precondition(rows.filter { $0.minY == 0 }.count == firstRow)
            precondition(abs(rows[firstRow - 1].maxX - width) < 0.001)
            precondition(abs(rows[0].height - (firstRow == 4 ? 190.98 : 183.66)) < 0.5)
            precondition(abs(rows[firstRow].height - (firstRow == 4 ? 220 : 188.33)) < 0.5)
        }
        let panorama: [CGFloat] = [1, 1, 1, 12]
        let panoramaRows = LibraryWallGeometry.frames(width: 600, tileSize: 155, gap: 32, justified: true,
                                                      aspects: panorama) { index, w in w / panorama[index] }
        precondition(panoramaRows[0].height > 100 && panoramaRows[3].minY > panoramaRows[2].maxY)
        let inset = LibraryWallGeometry.tileSpacing(32)
        let coverHeight = grid.width / LibraryWallGeometry.gridAspect
        let positions = (0..<grid.count).map { 224 + inset + CGFloat($0) * (grid.width + 32) }
        precondition(positions == [256, 512, 768, 1024])
        precondition(coverHeight == 168)
        precondition(84.5 + coverHeight + LibraryWallGeometry.gridCaptionHeight + 32 == 312.5)
        let wide = LibraryWallGeometry.gridColumns(containerWidth: 1504, scale: 100, gap: 32)
        precondition(wide.count == 5 && abs(wide.width - 262.4) < 0.001)
        let narrow = LibraryWallGeometry.gridColumns(containerWidth: 500, scale: 180, gap: 32)
        precondition(narrow.count == 1 && narrow.width == 436)
        let adjusted = LibraryWallGeometry.gridColumns(containerWidth: 1056, scale: 100, gap: 20)
        precondition(adjusted.count == 4 && adjusted.width == 239)
        precondition(2 * LibraryWallGeometry.tileSpacing(20) + 3 * 20 + 4 * adjusted.width == 1056)
        precondition(LibraryWallGeometry.tileSpacing(.nan) == 32)
        precondition(LibraryWallGeometry.tileGapRange == 8...48)
        precondition(LibraryWallGeometry.tileSpacing(4) == 8)
        precondition(LibraryWallGeometry.tileSpacing(6) == 8)
        precondition(LibraryWallGeometry.tileSpacing(44) == 44)
        precondition(LibraryWallGeometry.tileSpacing(48) == 48)
        precondition(LibraryWallGeometry.tileSpacing(52) == 48)
        print("Library wall fixtures passed")
    }

    static func write(_ path: URL, width: Int, height: Int, orientation: Int) {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let destination = CGImageDestinationCreateWithURL(path as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
    }
}
