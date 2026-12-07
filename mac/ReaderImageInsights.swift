import ImageIO
import SwiftUI

struct ReaderImageInsights: View {
    let itemID: String
    let file: URL
    let vault: URL
    @State private var colors: [String] = []
    @State private var matches: [ImageReference]?
    @State private var presented: ImageReference?
    @State private var searching = false
    @State private var mode: ImageSimilarityMode = .visual
    @State private var searchID: UUID?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ForEach(colors, id: \.self) { hex in
                    if let swatch = CaptureSwatch(hex: "#\(hex)") {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(swatch.color)
                            .frame(width: 24, height: 20)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.quaternary))
                            .accessibilityLabel("Dominant color \(swatch.hex)")
                            .help(swatch.hex)
                    }
                }
                Spacer()
                Menu {
                    Button("Visual similarity") { start(.visual) }
                    Button("Composition") { start(.composition) }
                } label: {
                    Label("Find Similar Images", systemImage: "photo.on.rectangle.angled")
                } primaryAction: {
                    start(.visual)
                }
                .disabled(searching)
                if searching { Button("Cancel") { searchID = nil } }
                if searching { ProgressView().controlSize(.small) }
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            if let matches {
                if mode == .composition { Text("Composition matches").font(.caption).foregroundStyle(.secondary) }
                if matches.isEmpty {
                    Text("No other comparable images found.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(matches) { match in
                        Button(match.title) { presented = match }
                            .buttonStyle(.link)
                            .lineLimit(1)
                    }
                }
            }
        }
        .task(id: file) {
            let palette = await Task.detached(priority: .utility) { Self.dominantColors(for: file) }.value
            if !Task.isCancelled { colors = palette }
        }
        .task(id: searchID) {
            guard searchID != nil else {
                searching = false
                return
            }
            await findSimilar()
        }
        .sheet(item: $presented) { match in
            VStack {
                Text(match.title).font(.headline)
                if let image = NSImage(contentsOf: match.file) {
                    Image(nsImage: image).resizable().scaledToFit()
                        .accessibilityLabel(match.title)
                } else {
                    Text("Image unavailable.")
                }
                Button("Done") { presented = nil }.keyboardShortcut(.cancelAction)
            }
            .padding()
            .frame(width: 480, height: 360)
        }
    }

    private func start(_ selectedMode: ImageSimilarityMode) {
        matches = nil
        mode = selectedMode
        searchID = UUID()
    }

    private func findSimilar() async {
        searching = true
        error = nil
        matches = nil
        do {
            let result = try await VaultImageSearch.shared.search(itemID: itemID, file: file, vault: vault, mode: mode)
            try Task.checkCancellation()
            matches = result
            searching = false
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            self.error = "Could not compare images. \(error.localizedDescription)"
            searching = false
        }
    }

    struct ImageReference: Identifiable, Sendable {
        let id: String
        let title: String
        let file: URL
        let createdAt: Int
        let spaceSelectors: [String]
    }

    nonisolated static func dominantColors(for file: URL) -> [String] {
        guard let image = thumbnail(for: file, maxPixels: 48),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        var bins: [Int: (count: Int, red: Int, green: Int, blue: Int)] = [:]
        for offset in stride(from: 0, to: image.width * image.height * 4, by: 4) {
            let alpha = Int(data[offset + 3])
            guard alpha >= 128 else { continue }
            let red = min(255, Int(data[offset]) * 255 / alpha)
            let green = min(255, Int(data[offset + 1]) * 255 / alpha)
            let blue = min(255, Int(data[offset + 2]) * 255 / alpha)
            let bucket = (red / 64) * 16 + (green / 64) * 4 + blue / 64
            bins[bucket, default: (0, 0, 0, 0)].count += 1
            bins[bucket, default: (0, 0, 0, 0)].red += red
            bins[bucket, default: (0, 0, 0, 0)].green += green
            bins[bucket, default: (0, 0, 0, 0)].blue += blue
        }
        return bins.sorted {
            $0.value.count == $1.value.count ? $0.key < $1.key : $0.value.count > $1.value.count
        }.prefix(3).map { _, bin in
            String(format: "%02X%02X%02X", bin.red / bin.count, bin.green / bin.count, bin.blue / bin.count)
        }
    }

    nonisolated static func thumbnail(for file: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ] as CFDictionary)
    }
}
