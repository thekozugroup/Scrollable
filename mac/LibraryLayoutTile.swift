import SwiftUI

struct LibraryLayoutTile: View {
    let layout: LibraryLayout
    let selected: Bool

    var body: some View {
        VStack(spacing: 8) {
            Canvas { context, size in
                let window = CGRect(x: (size.width - 88) / 2, y: 10, width: 88, height: 52)
                context.fill(Path(roundedRect: window, cornerRadius: 6), with: .color(Color(nsColor: .windowBackgroundColor)))
                var content = context
                content.translateBy(x: window.minX + 5, y: window.minY + 10)
                for dot in 0..<3 {
                    let rect = CGRect(x: window.minX + 5 + CGFloat(dot) * 5, y: window.minY + 3, width: 3, height: 3)
                    context.fill(Path(ellipseIn: rect), with: .color(.secondary.opacity(0.5)))
                }
                for (index, rect) in rectangles.enumerated() {
                    let alpha = rect.height < 4 ? 0.17 : 0.13 + Double(index % 4) * 0.045
                    content.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.primary.opacity(alpha)))
                }
            }
            .frame(height: 72)
            .background(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .padding(-4)
                }
            }
            .accessibilityHidden(true)

            Text(layout.rawValue)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(selected ? Color.accentColor : .clear, in: Capsule())
        }
        .contentShape(Rectangle())
    }

    private var rectangles: [CGRect] {
        switch layout {
        case .grid:
            (0..<8).map { CGRect(x: ($0 % 4) * 20, y: ($0 / 4) * 19, width: 17, height: 17) }
        case .masonry:
            [
                CGRect(x: 0, y: 0, width: 17, height: 21), CGRect(x: 0, y: 24, width: 17, height: 17),
                CGRect(x: 20, y: 0, width: 17, height: 11), CGRect(x: 20, y: 14, width: 17, height: 17),
                CGRect(x: 20, y: 34, width: 17, height: 7), CGRect(x: 40, y: 0, width: 17, height: 26),
                CGRect(x: 40, y: 29, width: 17, height: 12), CGRect(x: 60, y: 0, width: 17, height: 16),
                CGRect(x: 60, y: 19, width: 17, height: 22),
            ]
        case .justified:
            [
                CGRect(x: 0, y: 0, width: 23, height: 17), CGRect(x: 26, y: 0, width: 17, height: 17),
                CGRect(x: 46, y: 0, width: 32, height: 17), CGRect(x: 0, y: 20, width: 15, height: 17),
                CGRect(x: 18, y: 20, width: 34, height: 17), CGRect(x: 55, y: 20, width: 23, height: 17),
            ]
        case .list:
            [35, 28, 42, 24].enumerated().flatMap { row, width in
                let y = row * 10
                return [
                    CGRect(x: 0, y: y, width: 7, height: 7),
                    CGRect(x: 11, y: y + 2, width: width, height: 2),
                    CGRect(x: 70, y: y + 2, width: 7, height: 2),
                ]
            }
        }
    }
}

struct LibraryDisplaySlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    let label: String
    let accessibilityUnit: String

    var body: some View {
        let width = 115.0
        let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        let filled = min(width, max(0, width * fraction))
        let number = Int(value.rounded())
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.primary.opacity(0.09))
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.accentColor).frame(width: filled)
            }
            .overlay(alignment: .leading) {
                if filled >= 8 {
                    Capsule().fill(.white.opacity(0.72)).frame(width: 2, height: 10)
                        .offset(x: filled - 6)
                }
            }
            .overlay(alignment: .trailing) {
                Text("\(number)\(unit)").font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(filled > width - 28 ? Color.white : Color.secondary)
                    .padding(.trailing, 7)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .frame(width: width, height: 22)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let offset = min(1, max(0, drag.location.x / width)) * (range.upperBound - range.lowerBound)
                set(range.lowerBound + (offset / step).rounded() * step)
            })
            .focusable()
            .onKeyPress(.leftArrow) { set(value - step); return .handled }
            .onKeyPress(.rightArrow) { set(value + step); return .handled }
            .accessibilityRepresentation {
                Slider(value: $value, in: range, step: step) { Text(label) }
                    .accessibilityValue("\(number) \(accessibilityUnit)")
            }
    }

    private func set(_ proposed: Double) {
        value = min(range.upperBound, max(range.lowerBound, proposed))
    }
}
