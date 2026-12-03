import ImageIO
import SwiftUI
import Vision

struct ReaderImageInsights: View {
    let itemID: String
    let file: URL
    let vault: URL
    @State private var colors: [String] = []
    @State private var matches: [ImageReference]?
    @State private var presented: ImageReference?
    @State private var searching = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ForEach(colors, id: \.self) { hex in
                    let value = UInt32(hex, radix: 16) ?? 0
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                                    blue: Double(value & 255) / 255))
                        .frame(width: 24, height: 20)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.quaternary))
                        .accessibilityLabel("Dominant color #\(hex)")
                        .help("#\(hex)")
                }
                Spacer()
                Button("Find Similar Images", systemImage: "photo.on.rectangle.angled") {
                    Task { await findSimilar() }
                }
                .disabled(searching)
                if searching { ProgressView().controlSize(.small) }
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            if let matches {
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

    private func findSimilar() async {
        searching = true
        error = nil
        defer { searching = false }
        do {
            // shortcut: Compare up to 48 recent indexed images on demand, revisit for an indexed vault-wide search.
            let data = try await VaultRPC.call("list", ["kind": "image", "limit": 48], vault: vault)
            let candidates = try JSONDecoder().decode([Capture].self, from: data).compactMap { item -> ImageReference? in
                guard item.id != itemID, let path = item.file, path.hasPrefix("/") else { return nil }
                return ImageReference(id: item.id, title: item.title, file: URL(fileURLWithPath: path))
            }
            matches = try await Task.detached(priority: .utility) {
                try Self.closest(to: file, in: candidates)
            }.value
        } catch {
            self.error = "Could not compare images. \(error.localizedDescription)"
        }
    }

    struct ImageReference: Identifiable, Sendable {
        let id: String
        let title: String
        let file: URL
    }

    nonisolated static func closest(to file: URL, in candidates: [ImageReference]) throws -> [ImageReference] {
        guard !candidates.isEmpty else { return [] }
        let source = try featurePrint(for: file)
        let ranked = candidates.compactMap { item -> (ImageReference, Float)? in
            guard let print = try? featurePrint(for: item.file) else { return nil }
            var distance: Float = 0
            guard (try? source.computeDistance(&distance, to: print)) != nil, distance.isFinite else { return nil }
            return (item, distance)
        }
        return ranked.sorted { $0.1 < $1.1 }.prefix(3).map { $0.0 }
    }

    nonisolated private static func featurePrint(for file: URL) throws -> VNFeaturePrintObservation {
        guard let image = thumbnail(for: file, maxPixels: 512) else { throw CocoaError(.fileReadCorruptFile) }
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let print = request.results?.first else { throw CocoaError(.fileReadCorruptFile) }
        return print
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

    nonisolated private static func thumbnail(for file: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ] as CFDictionary)
    }
}
