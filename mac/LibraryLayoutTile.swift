import SwiftUI

struct LibraryLayoutTile: View {
    let layout: LibraryLayout
    let selected: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        VStack(spacing: 9) {
            Canvas { context, size in
                let window = CGRect(x: (size.width - 88) / 2, y: 10, width: 88, height: 52)
                let outline = Path(roundedRect: window, cornerRadius: 6)
                let surface = Color(white: dark ? 0.23 : 0.98)
                var shadow = context
                shadow.addFilter(.shadow(color: .black.opacity(dark ? 0.44 : 0.14), radius: 1.5, y: 0.7))
                shadow.fill(outline, with: .color(surface))
                context.stroke(outline, with: .color(dark ? .black.opacity(0.48) : .white.opacity(0.9)), lineWidth: 0.5)
                var content = context
                content.clip(to: outline)
                content.translateBy(x: window.minX + 5, y: window.minY + 10)
                for dot in 0..<3 {
                    let rect = CGRect(x: window.minX + 5 + CGFloat(dot) * 5, y: window.minY + 3.5, width: 3, height: 3)
                    context.fill(Path(ellipseIn: rect), with: .color(.secondary.opacity(0.5)))
                }
                for (index, rect) in rectangles.enumerated() {
                    let alpha = opacity(for: index, in: layout, dark: dark)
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
                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(selected ? Color.accentColor : .clear, in: Capsule())
        }
        .contentShape(Rectangle())
    }

    private func opacity(for index: Int, in layout: LibraryLayout, dark: Bool) -> Double {
        switch layout {
        case .grid: [0.14, 0.09, 0.06, 0.12, 0.09, 0.10, 0.06, 0.14][index] + (dark ? -0.025 : 0)
        case .masonry: [0.15, 0.29, 0.12, 0.20, 0.10, 0.21, 0.14, 0.12, 0.29][index]
        case .justified: [0.09, 0.06, 0.14, 0.11, 0.06, 0.10][index]
        case .list: index.isMultiple(of: 3) ? 0.09 : (index % 3 == 1 ? 0.13 : 0.07)
        }
    }

    private var rectangles: [CGRect] {
        switch layout {
        case .grid:
            (0..<8).map { CGRect(x: ($0 % 4) * 20, y: ($0 / 4) * 20, width: 17, height: 17) }
        case .masonry:
            [
                CGRect(x: 0, y: 0, width: 17, height: 21), CGRect(x: 0, y: 24, width: 17, height: 18),
                CGRect(x: 20, y: 0, width: 17, height: 11), CGRect(x: 20, y: 14, width: 17, height: 17),
                CGRect(x: 20, y: 34, width: 17, height: 8), CGRect(x: 40, y: 0, width: 17, height: 25),
                CGRect(x: 40, y: 28, width: 17, height: 14), CGRect(x: 60, y: 0, width: 17, height: 16),
                CGRect(x: 60, y: 19, width: 17, height: 23),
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
    let roundsPointerValue: Bool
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
                let fraction = min(1, max(0, drag.location.x / width))
                let target = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                set(roundsPointerValue ? target.rounded() : target)
            })
            .focusable()
            .onKeyPress(.leftArrow) { set(value - keyboardStep); return .handled }
            .onKeyPress(.rightArrow) { set(value + keyboardStep); return .handled }
            .accessibilityRepresentation {
                Slider(value: $value, in: range) { Text(label) }
                    .accessibilityValue("\(number) \(accessibilityUnit)")
            }
    }

    private var keyboardStep: Double { roundsPointerValue ? 2 : 1 }

    private func set(_ proposed: Double) {
        value = min(range.upperBound, max(range.lowerBound, proposed))
    }
}
