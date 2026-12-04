import AVKit
import ImageIO
import SwiftUI

enum VideoHoverMode: String {
    case scrub, play
}

struct VideoPreviewStrip {
    private struct Metadata: Decodable {
        let frameCount: Int
        let frameWidth: Int
        let frameHeight: Int
    }

    private let image: CGImage
    private let metadata: Metadata

    init?(imageURL: URL, metadataURL: URL) {
        guard let file = try? FileHandle(forReadingFrom: metadataURL) else { return nil }
        defer { try? file.close() }
        guard let data = try? file.read(upToCount: 16_385), data.count <= 16_384,
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data),
              (1...64).contains(metadata.frameCount), (1...8192).contains(metadata.frameWidth),
              (1...8192).contains(metadata.frameHeight),
              let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = size[kCGImagePropertyPixelWidth] as? Int,
              let height = size[kCGImagePropertyPixelHeight] as? Int,
              width == metadata.frameWidth * metadata.frameCount,
              height == metadata.frameHeight, width * height <= 16 * 1024 * 1024,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.image = image
        self.metadata = metadata
    }

    static func index(_ fraction: CGFloat, count: Int) -> Int {
        min(count - 1, Int(max(0, min(1, fraction.isFinite ? fraction : 0)) * CGFloat(count)))
    }

    func frame(at fraction: CGFloat) -> CGImage? {
        let x = Self.index(fraction, count: metadata.frameCount) * metadata.frameWidth
        return image.cropping(to: CGRect(x: x, y: 0, width: metadata.frameWidth, height: metadata.frameHeight))
    }
}

struct LibraryVideoPreview: View {
    let file: URL
    let mode: VideoHoverMode
    let attachments: [PostAttachment]
    @State private var position: CGFloat?
    @State private var poster: CGImage?
    @State private var frame: CGImage?
    @State private var strip: VideoPreviewStrip?
    @State private var stripResolved = false
    @State private var visible = false

    private var scrubbing: Bool { mode == .scrub && visible && position != nil }
    private var scrubIndex: Int? {
        guard scrubbing, stripResolved, strip == nil, let position else { return nil }
        return VideoPreviewStrip.index(position, count: 60)
    }

    private var image: CGImage? {
        guard scrubbing, let position else { return poster }
        return strip?.frame(at: position) ?? frame ?? poster
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                } else {
                    Image(systemName: "film").foregroundStyle(.secondary)
                }
                if visible, position != nil, mode == .play {
                    HoverVideoPlayer(file: file).allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(point): position = point.x / max(1, geometry.size.width)
                case .ended: position = nil
                }
            }
        }
        .clipped()
        .onGeometryChange(for: Bool.self) { geometry in
            let scroll = NamedCoordinateSpace.scrollView(axis: .vertical)
            guard let viewport = geometry.bounds(of: scroll) else { return true }
            return CGRect(origin: .zero, size: viewport.size).intersects(geometry.frame(in: scroll))
        } action: { visible = $0 }
        .task(id: visible) {
            guard visible, poster == nil else { return }
            if let thumbnail = attachments.first(where: { $0.kind == "video_thumbnail" }) {
                let image = await LibraryImages.shared.thumbnail(for: thumbnail.path)
                if !Task.isCancelled { poster = image }
            }
            if poster == nil, !Task.isCancelled {
                let image = await Self.videoFrame(file, at: 0)
                if !Task.isCancelled { poster = image }
            }
        }
        .task(id: scrubbing) {
            strip = nil
            stripResolved = false
            guard scrubbing else { return }
            if let image = attachments.first(where: { $0.kind == "video_preview_strip" })?.fileURL,
               let metadata = attachments.first(where: { $0.kind == "video_preview_metadata" })?.fileURL {
                let decoded = await Task.detached(priority: .userInitiated) {
                    VideoPreviewStrip(imageURL: image, metadataURL: metadata)
                }.value
                guard !Task.isCancelled else { return }
                strip = decoded
            }
            stripResolved = true
        }
        .task(id: scrubIndex) {
            guard let index = scrubIndex else { frame = nil; return }
            let image = await Self.videoFrame(file, at: (Double(index) + 0.5) / 60)
            if !Task.isCancelled { frame = image }
        }
    }

    static func videoFrame(_ file: URL, at fraction: Double) async -> CGImage? {
        let asset = AVURLAsset(url: file)
        let time: Double
        if fraction == 0 { time = 0 }
        else {
            guard let duration = try? await asset.load(.duration).seconds, duration.isFinite, duration > 0 else { return nil }
            time = duration * fraction
        }
        guard !Task.isCancelled else { return nil }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 640, height: 640)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.15, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        return await withTaskCancellationHandler {
            try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
        } onCancel: {
            generator.cancelAllCGImageGeneration()
        }
    }
}

private struct HoverVideoPlayer: NSViewRepresentable {
    let file: URL

    final class Surface: NSView {
        private let player = AVQueuePlayer()
        private let looper: AVPlayerLooper

        init(file: URL) {
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: file))
            super.init(frame: .zero)
            player.isMuted = true
            let playback = AVPlayerLayer(player: player)
            playback.videoGravity = .resizeAspectFill
            layer = playback
            wantsLayer = true
            player.play()
        }

        required init?(coder: NSCoder) { nil }

        func stop() {
            player.pause()
            looper.disableLooping()
            player.removeAllItems()
        }
    }

    func makeNSView(context: Context) -> Surface { Surface(file: file) }
    func updateNSView(_ view: Surface, context: Context) {}
    static func dismantleNSView(_ view: Surface, coordinator: ()) { view.stop() }
}
