import Foundation

enum LibraryWallGeometry {
    static let gridInset: CGFloat = 32
    static let gridAspect: CGFloat = 4 / 3
    static let gridCaptionHeight: CGFloat = 28

    static func tilePercent(for size: Double) -> Double {
        size.isFinite ? min(180, max(75, size / 155 * 100)) : 100
    }

    static func tileSize(for percent: Double) -> Double {
        percent.isFinite ? min(180, max(75, percent)) / 100 * 155 : 155
    }

    static func gridColumns(containerWidth: CGFloat, scale: CGFloat, gap: CGFloat) -> (count: Int, width: CGFloat) {
        let width = max(1, containerWidth - 2 * gridInset)
        let minimum = 220 * scale / 100
        let count = max(1, Int((width + gap) / (minimum + gap)))
        return (count, (width - CGFloat(count - 1) * gap) / CGFloat(count))
    }

    static func frames(
        width: CGFloat, tileSize: CGFloat, gap: CGFloat, justified: Bool, aspects: [CGFloat],
        height: (Int, CGFloat) -> CGFloat
    ) -> [CGRect] {
        guard width.isFinite, width > 0, !aspects.isEmpty else { return [] }
        let width = min(width, 16_384)
        let size = tileSize.isFinite ? min(max(tileSize, 120), 280) : 155
        let gap = gap.isFinite ? min(max(gap, 0), 44) : 32
        let columns = max(1, Int((width + gap) / (size + gap)))
        let columnWidth = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)

        if !justified {
            var bottoms = Array(repeating: CGFloat.zero, count: columns)
            return aspects.indices.map { index in
                let column = bottoms.indices.min { bottoms[$0] < bottoms[$1] } ?? 0
                let frame = CGRect(x: CGFloat(column) * (columnWidth + gap), y: bottoms[column],
                                   width: columnWidth, height: height(index, columnWidth))
                bottoms[column] = frame.maxY + gap
                return frame
            }
        }

        var result: [CGRect] = []
        var y: CGFloat = 0
        var start = 0
        let ratios = aspects.map { $0.isFinite && $0 > 0 ? $0 : 1 }
        while start < ratios.count {
            var end = start
            var sum: CGFloat = 0
            var naturalWidth: CGFloat = 0
            repeat {
                sum += ratios[end]
                end += 1
                naturalWidth = sum * size + CGFloat(end - start - 1) * gap
            } while end < ratios.count && naturalWidth < width && CGFloat(end - start) * gap < width

            let available = width - gap * CGFloat(end - start - 1)
            let imageHeight = naturalWidth < width ? size : available / sum
            var x: CGFloat = 0
            var bottom = y
            for index in start..<end {
                let itemWidth = imageHeight * ratios[index]
                let frame = CGRect(x: x, y: y, width: itemWidth, height: height(index, itemWidth))
                result.append(frame)
                x = frame.maxX + gap
                bottom = max(bottom, frame.maxY)
            }
            y = bottom + gap
            start = end
        }
        return result
    }
}
