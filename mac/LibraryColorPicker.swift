import AppKit
import SwiftUI

struct LibraryColorPicker: View {
    static let width: CGFloat = 240

    struct Swatch: Decodable, Identifiable {
        let hex: String
        var count = 0
        var id: String { hex }
        var title: String { LibraryColorPicker.title(hex) }
        var label: String { count == 0 ? title : "\(title), \(count) \(count == 1 ? "capture" : "captures")" }
    }

    private static let neutrals = ["#F4F4F4", "#C6C6C6", "#8E8E8E", "#535353", "#1C1C1C", "#8C7054"]
    private static let accents = ["#10516C", "#C3422D", "#E4D91E", "#47138E", "#603777", "#BF3E2B", "#CC9253"]
    private static let neutralTitles = ["White", "Silver", "Grey", "Graphite", "Black", "Taupe"]

    let currentHex: String?
    let namedColor: String?
    let resultCount: Int
    let vault: URL
    let apply: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hue = 13.0 / 360
    @State private var saturation = 0.55
    @State private var brightness = 0.76
    @State private var draft = ""
    @State private var invalidDraft = false
    @State private var vaultSwatches: [Swatch] = []
    @State private var sampler: NSColorSampler?

    private var swatches: [Swatch] {
        let neutrals = Self.neutrals.map { hex in
            vaultSwatches.first { $0.hex == hex } ?? Swatch(hex: hex)
        }
        let accents = vaultSwatches.filter { !Self.neutrals.contains($0.hex) }
        let existing = Set(neutrals.map(\.hex) + accents.map(\.hex))
        let fallback = Self.accents.filter { !existing.contains($0) }.map { Swatch(hex: $0) }
        return Array((neutrals + accents + fallback).prefix(13))
    }

    private var title: String? { currentHex.map(Self.title) ?? namedColor?.capitalized }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                colorPlane
                    .frame(height: 140)
                hueStrip
                    .frame(height: 16)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                    swatch(nil)
                    ForEach(swatches) { swatch($0) }
                }
                HStack(spacing: 6) {
                    HStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(currentHex.flatMap(CaptureSwatch.init(hex:))?.color ?? Color.secondary.opacity(0.35))
                            .frame(width: 14, height: 14)
                            .accessibilityHidden(true)
                        TextField(title == nil ? "Any colour, or type a hex" : "Hex", text: $draft)
                            .textFieldStyle(.plain)
                            .accessibilityLabel("Hex color")
                            .onSubmit(commitDraft)
                            .onChange(of: draft) { _, _ in invalidDraft = false }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        if invalidDraft { RoundedRectangle(cornerRadius: 8).strokeBorder(.red) }
                    }
                    Button(action: sampleScreen) {
                        Image(systemName: "eyedropper").font(.system(size: 15))
                            .frame(width: 28, height: 28)
                            .background(.quaternary, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pick a colour from the screen")
                }
                if invalidDraft {
                    Text("Enter six hex digits, such as #E63D2F.")
                        .font(.caption).foregroundStyle(.red)
                }
            }
            .padding(10)
            Divider()
            HStack {
                Text(title ?? "Any colour").fontWeight(.semibold).lineLimit(1)
                Spacer(minLength: 2)
                if title != nil {
                    Text(resultCount == 0 ? "none yet" : "\(resultCount) \(resultCount == 1 ? "capture" : "captures")")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
        }
        .frame(width: Self.width)
        .font(.system(size: 13))
        .onAppear { load(currentHex) }
        .onChange(of: currentHex) { _, value in load(value) }
        .task(id: vault) {
            guard let data = try? await VaultRPC.call("library_color_swatches", [:], vault: vault),
                  !Task.isCancelled else { return }
            vaultSwatches = (try? JSONDecoder().decode([Swatch].self, from: data)) ?? []
        }
        .onExitCommand { dismiss() }
    }

    private var colorPlane: some View {
        GeometryReader { plane in
            LinearGradient(colors: [.white, Color(hue: hue, saturation: 1, brightness: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .overlay {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    marker.position(x: max(9, min(plane.size.width - 9, saturation * plane.size.width)),
                                    y: max(9, min(plane.size.height - 9, (1 - brightness) * plane.size.height)))
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    saturation = unit(drag.location.x / plane.size.width)
                    brightness = 1 - unit(drag.location.y / plane.size.height)
                }.onEnded { _ in commitColor() })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colour strength and brightness")
        .accessibilityValue("\(Int(saturation * 100)) percent saturation, \(Int(brightness * 100)) percent brightness")
        .accessibilityAction(named: Text("Increase saturation")) { saturation = unit(saturation + 0.05); commitColor() }
        .accessibilityAction(named: Text("Decrease saturation")) { saturation = unit(saturation - 0.05); commitColor() }
        .accessibilityAction(named: Text("Increase brightness")) { brightness = unit(brightness + 0.05); commitColor() }
        .accessibilityAction(named: Text("Decrease brightness")) { brightness = unit(brightness - 0.05); commitColor() }
    }

    private var hueStrip: some View {
        GeometryReader { strip in
            LinearGradient(colors: (0...6).map { Color(hue: Double($0) / 6, saturation: 1, brightness: 1) },
                           startPoint: .leading, endPoint: .trailing)
                .clipShape(Capsule())
                .overlay(alignment: .topLeading) {
                    marker.position(x: max(9, min(strip.size.width - 9, hue * strip.size.width)), y: strip.size.height / 2)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    hue = unit(drag.location.x / strip.size.width)
                }.onEnded { _ in commitColor() })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hue")
        .accessibilityValue("\(Int(hue * 360)) degrees")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: hue = (hue + 1.0 / 36).truncatingRemainder(dividingBy: 1)
            case .decrement: hue = (hue + 35.0 / 36).truncatingRemainder(dividingBy: 1)
            @unknown default: return
            }
            commitColor()
        }
    }

    private var marker: some View {
        Circle().strokeBorder(.white.opacity(0.95), lineWidth: 2.5)
            .frame(width: 18, height: 18)
            .shadow(color: .black.opacity(0.3), radius: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func swatch(_ option: Swatch?) -> some View {
        let selected = currentHex == option?.hex && namedColor == nil
        return Button { apply(option?.hex); load(option?.hex) } label: {
            RoundedRectangle(cornerRadius: 6)
                .fill(option.flatMap { CaptureSwatch(hex: $0.hex)?.color } ?? Color.secondary.opacity(0.15))
                .overlay {
                    if option == nil { Image(systemName: "line.diagonal").foregroundStyle(.secondary) }
                }
                .overlay {
                    if selected { RoundedRectangle(cornerRadius: 6).strokeBorder(.primary, lineWidth: 1.5) }
                }
                .frame(height: 28)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option?.label ?? "Any colour")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func commitDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { apply(nil); load(nil); return }
        guard let swatch = CaptureSwatch(hex: text.hasPrefix("#") ? text : "#" + text) else {
            invalidDraft = true
            return
        }
        apply(swatch.hex)
        load(swatch.hex)
    }

    private func load(_ hex: String?) {
        invalidDraft = false
        draft = hex ?? ""
        if let rgb = hex.flatMap(Self.rgb) {
            if rgb.saturationComponent > 0 && rgb.brightnessComponent > 0 { hue = rgb.hueComponent }
            saturation = rgb.saturationComponent
            brightness = rgb.brightnessComponent
        }
    }

    private func commitColor() {
        let color = NSColor(Color(hue: hue, saturation: saturation, brightness: brightness))
        guard let hex = CaptureSwatch.hex(for: color) else { return }
        apply(hex)
        draft = hex
        invalidDraft = false
    }

    private func sampleScreen() {
        guard sampler == nil else { return }
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { color in
            self.sampler = nil
            guard let color, let hex = CaptureSwatch.hex(for: color) else { return }
            apply(hex)
            load(hex)
        }
    }

    private func unit(_ value: CGFloat) -> Double { min(1, max(0, Double(value))) }

    private static func rgb(_ hex: String) -> NSColor? {
        guard let swatch = CaptureSwatch(hex: hex) else { return nil }
        return NSColor(swatch.color).usingColorSpace(.sRGB)
    }

    static func title(_ hex: String) -> String {
        if let index = neutrals.firstIndex(of: hex) { return neutralTitles[index] }
        guard let color = rgb(hex) else { return hex }
        let hue = color.hueComponent * 360
        let brightness = color.brightnessComponent
        if brightness < 0.15 { return "Black" }
        if color.saturationComponent < 0.16 {
            return brightness > 0.9 ? "White" : brightness > 0.66 ? "Silver" : brightness > 0.4 ? "Grey" : "Graphite"
        }
        switch hue {
        case 0..<16, 346...360: return "Red"
        case 16..<47: return brightness < 0.65 ? "Brown" : "Orange"
        case 47..<74: return "Yellow"
        case 74..<164: return "Green"
        case 164..<193: return "Teal"
        case 193..<260: return brightness < 0.55 ? "Navy" : "Blue"
        case 260..<305: return "Purple"
        default: return "Pink"
        }
    }
}
