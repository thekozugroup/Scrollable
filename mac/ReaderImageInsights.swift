import ImageIO
import SwiftUI

struct ReaderZoomControls: View {
    @Binding var zoom: Double

    var body: some View {
        HStack(spacing: 6) {
            Slider(value: $zoom, in: 1...4) { Text("Image zoom") }
                .labelsHidden()
                .frame(minWidth: 66, idealWidth: 108, maxWidth: 128)
                .accessibilityValue(zoom.formatted(.percent.precision(.fractionLength(0))))
            Button { zoom = 1 } label: {
                Label("Fit image to window", systemImage: "arrow.down.right.and.arrow.up.left")
                    .labelStyle(.iconOnly)
                    .frame(width: 28, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(LibraryPressStyle())
            .help("Fit image to window")
            .disabled(zoom == 1)
        }
        .modifier(LibraryToolbarCapsule(horizontalPadding: 10))
    }
}

struct ReaderImageInsights: View {
    @EnvironmentObject private var model: LibraryModel
    @ObservedObject private var similarityModel = SimilarityModel.shared
    let itemID: String
    let file: URL
    let vault: URL
    @Binding var zoom: Double
    @State private var colors: [String] = []
    @State private var matches: [ImageReference]?
    @State private var presented: ImageReference?
    @State private var searching = false
    @State private var similarActive = false
    @State private var searchID: UUID?
    @State private var error: String?
    @State private var curation = ImageCuration()

    private var anchor: ImageCuration.Image {
        .init(id: itemID, title: "", file: file)
    }
    private var modelReady: Bool { curation.useBuiltIn || similarityModel.state == .ready }

    private var palette: some View {
        HStack(spacing: 4) {
            ForEach(colors, id: \.self) { hex in
                if let swatch = CaptureSwatch(hex: "#\(hex)") {
                    Circle().fill(swatch.color)
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(.quaternary))
                        .accessibilityLabel("Dominant color \(swatch.hex)")
                        .help(swatch.hex)
                }
            }
        }
    }

    private var compare: some View {
        Button {
            if similarActive {
                searchID = nil
                similarActive = false
                matches = nil
                searching = false
                error = nil
                return
            }
            similarActive = true
            if modelReady { start() }
            else { similarityModel.start() }
        } label: {
            HStack(spacing: 6) {
                if searching { ProgressView().controlSize(.small) }
                else { Image(systemName: "photo.on.rectangle.angled") }
                Text(searching ? "Cancel" : similarActive ? "Hide Similar" : "Find Similar Images")
            }
            .padding(.horizontal, 12).frame(height: 34).contentShape(Capsule())
        }
        .buttonStyle(LibraryPressStyle())
        .modifier(LibraryToolbarCapsule())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    palette.frame(maxWidth: .infinity, alignment: .leading)
                    ReaderZoomControls(zoom: $zoom)
                    compare.fixedSize().frame(maxWidth: .infinity, alignment: .trailing)
                }
                VStack(spacing: 8) {
                    HStack { palette; Spacer(); compare }
                    ReaderZoomControls(zoom: $zoom)
                }
            }
            if similarActive && !modelReady {
                SimilarityModelStatus(state: similarityModel.state, cancel: similarityModel.cancel,
                                      retry: similarityModel.start, useBuiltIn: { curation.useBuiltIn = true })
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            if similarActive { ImageCurationTray(anchor: anchor, curation: $curation, model: model) }
            if let matches {
                if matches.isEmpty {
                    Text("No other comparable images found.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(matches) { match in
                                VStack(alignment: .leading, spacing: 4) {
                                    Button { presented = match } label: {
                                        ReaderSimilarThumbnail(match: match)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(match.curationImage.name)
                                    .accessibilityHint("Open image preview")
                                    HStack(spacing: 4) {
                                        if curation.picks.contains(where: { $0.id == match.id }) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(Color.accentColor)
                                                .accessibilityLabel("In collection")
                                        }
                                        if let signals = match.signals { MatchExplanation(signals: signals) }
                                        Spacer(minLength: 0)
                                        ImageCurationMenu(target: .image(match.curationImage, $curation), model: model)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .task(id: file) {
            let palette = await Task.detached(priority: .utility) { Self.dominantColors(for: file) }.value
            if !Task.isCancelled { colors = palette }
        }
        .onChange(of: curation.references) { _, _ in if similarActive && modelReady { start() } }
        .onChange(of: modelReady) { _, ready in if similarActive && ready { start() } }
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
                CaptureThumbnail(path: match.file.path, version: nil, fillsFrame: false)
                    .accessibilityLabel(match.title)
                HStack {
                    ImageCurationMenu(target: .image(match.curationImage, $curation), model: model)
                    Button("Done") { presented = nil }.keyboardShortcut(.cancelAction)
                }
            }
            .padding()
            .frame(width: 480, height: 360)
        }
    }

    private func start() {
        matches = nil
        searchID = UUID()
    }

    private func findSimilar() async {
        searching = true
        error = nil
        matches = nil
        do {
            let anchors = ([anchor] + curation.references).map(\.anchor)
            let result = try await VaultImageSearch.shared.search(
                anchors: anchors, vault: vault, limit: 12, useBuiltIn: curation.useBuiltIn)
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
        var signals: ImageMatchSignals? = nil
        var curationImage: ImageCuration.Image { .init(id: id, title: title, file: file) }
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

private struct ReaderSimilarThumbnail: View {
    let match: ReaderImageInsights.ImageReference
    @State private var thumbnail: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .frame(width: 100, height: 72)
            .clipped()
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
            Text(match.title.isEmpty ? "Untitled image" : match.title)
                .font(.caption)
                .lineLimit(1)
                .frame(width: 100, alignment: .leading)
        }
        .contentShape(Rectangle())
        .task(id: match.file) {
            thumbnail = nil
            let image = await LibraryImages.shared.thumbnail(for: match.file.path)
            if !Task.isCancelled { thumbnail = image }
        }
    }
}
