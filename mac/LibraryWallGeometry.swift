import Foundation

enum LibraryWallGeometry {
    static let gridAspect: CGFloat = 4 / 3
    static let gridCaptionHeight: CGFloat = 28
    static let wallCaptionHeight: CGFloat = 36
    static let tilePercentRange = 60.0...220.0
    static let tileGapRange = 8.0...48.0
    private static let defaultWallSize: CGFloat = 220

    static func listRowHeight(compact: Bool) -> CGFloat { compact ? 44 : 76 }

    static func listPreviewSize(compact: Bool) -> CGSize {
        compact ? CGSize(width: 16, height: 12) : CGSize(width: 40, height: 30)
    }

    private static func clampedTilePercent(_ percent: Double) -> Double {
        guard percent.isFinite else { return 100 }
        return min(tilePercentRange.upperBound, max(tilePercentRange.lowerBound, percent))
    }

    static func tilePercent(for size: Double) -> Double {
        clampedTilePercent(size / 155 * 100)
    }

    static func tileSize(for percent: Double) -> Double {
        clampedTilePercent(percent) / 100 * 155
    }

    static func keyboardZoomPercent(from percent: Double, increasing: Bool) -> Double {
        let next = increasing ? percent * 1.12 : percent / 1.12
        return tilePercentRange.contains(next) ? next : percent
    }

    static func pinchZoomPercent(from percent: Double, magnification: Double) -> Double {
        guard magnification.isFinite, magnification > 0 else { return clampedTilePercent(percent) }
        return clampedTilePercent(percent * min(magnification, 4))
    }

    static func tileSpacing(_ gap: CGFloat) -> CGFloat {
        gap.isFinite ? min(tileGapRange.upperBound, max(tileGapRange.lowerBound, gap)) : 32
    }

    static func gridColumns(containerWidth: CGFloat, scale: CGFloat, gap: CGFloat) -> (count: Int, width: CGFloat) {
        let gap = tileSpacing(gap)
        let containerWidth = containerWidth.isFinite ? min(containerWidth, 16_384) : 360
        let width = max(1, containerWidth - 2 * gap)
        let minimum = defaultWallSize * clampedTilePercent(scale) / 100
        let count = max(1, Int((width + gap) / (minimum + gap)))
        return (count, (width - CGFloat(count - 1) * gap) / CGFloat(count))
    }

    static func frames(
        width: CGFloat, tileSize: CGFloat, gap: CGFloat, justified: Bool, aspects: [CGFloat],
        height: (Int, CGFloat) -> CGFloat
    ) -> [CGRect] {
        guard width.isFinite, width > 0, !aspects.isEmpty else { return [] }
        let width = min(width, 16_384)
        let size = defaultWallSize * tilePercent(for: tileSize) / 100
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
            while end < ratios.count {
                let available = width - CGFloat(end - start) * gap
                if available <= 0 { break }
                let nextSum = sum + ratios[end]
                // Keep an unusually wide image from reducing the whole row to a strip.
                if end > start && available / nextSum < size / 2 { break }
                sum = nextSum
                end += 1
                if sum * size >= available { break }
            }

            let available = width - gap * CGFloat(end - start - 1)
            let imageHeight = min(size, available / sum)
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

    // Both layouts place tiles in ascending top-edge order. A tall tile can span many rows.
    struct ViewportIndex {
        let frames: [CGRect]
        private let bottomEdges: [CGFloat]
        private static let block = 32
        var height: CGFloat { bottomEdges.last ?? 0 }

        init(_ frames: [CGRect]) {
            self.frames = frames
            var edges: [CGFloat] = []
            edges.reserveCapacity(frames.count / Self.block + 1)
            var bottom: CGFloat = 0
            for (index, frame) in frames.enumerated() {
                bottom = max(bottom, frame.maxY)
                if (index + 1).isMultiple(of: Self.block) || index == frames.count - 1 {
                    edges.append(bottom)
                }
            }
            bottomEdges = edges
        }

        func visibleIndices(y: Range<CGFloat>) -> [Int] {
            var low = 0, high = bottomEdges.count
            while low < high {
                let mid = (low + high) / 2
                if bottomEdges[mid] < y.lowerBound { low = mid + 1 } else { high = mid }
            }
            var index = low * Self.block
            var visible: [Int] = []
            while index < frames.count, frames[index].minY <= y.upperBound {
                if frames[index].maxY >= y.lowerBound { visible.append(index) }
                index += 1
            }
            return visible
        }
    }
}
