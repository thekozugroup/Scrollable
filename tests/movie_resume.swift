import AppKit
import AVKit
import SwiftUI
import CoreVideo

@main
struct MovieResumeFixture {
    @MainActor static func main() async throws {
        precondition(CommandLine.arguments.count == 3)
        precondition(NSApplication.shared.setActivationPolicy(.prohibited))
        let movie = URL(fileURLWithPath: CommandLine.arguments[1])
        let writer = try AVAssetWriter(outputURL: movie, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        precondition(writer.canAdd(input)); writer.add(input)
        precondition(writer.startWriting()); writer.startSession(atSourceTime: .zero)
        for index in 0..<200 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            var buffer: CVPixelBuffer?
            precondition(CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer) == kCVReturnSuccess)
            let pixel = buffer!
            CVPixelBufferLockBaseAddress(pixel, [])
            memset(CVPixelBufferGetBaseAddress(pixel)!, Int32(index % 255), CVPixelBufferGetDataSize(pixel))
            CVPixelBufferUnlockBaseAddress(pixel, [])
            precondition(adaptor.append(pixel, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 10)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        precondition(writer.status == .completed, writer.error?.localizedDescription ?? "movie generation failed")
        let asset = AVURLAsset(url: movie)
        let duration = try await asset.load(.duration).seconds
        precondition(duration >= 15 && duration <= 25)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        precondition(!tracks.isEmpty)
        let early = await LibraryVideoPreview.videoFrame(movie, at: 0.1)
        let late = await LibraryVideoPreview.videoFrame(movie, at: 0.8)
        precondition(early?.width == 64 && late?.width == 64)
        precondition(early?.dataProvider?.data != late?.dataProvider?.data)
        let stripPath = movie.deletingLastPathComponent().appendingPathComponent("strip.png")
        let metadataPath = stripPath.deletingPathExtension().appendingPathExtension("json")
        let context = CGContext(data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1)); context.fill(CGRect(x: 2, y: 0, width: 2, height: 2))
        try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: stripPath)
        try Data(#"{"frameCount":2,"frameWidth":2,"frameHeight":2}"#.utf8).write(to: metadataPath)
        let strip = VideoPreviewStrip(imageURL: stripPath, metadataURL: metadataPath)!
        precondition(VideoPreviewStrip.index(-1, count: 2) == 0 && VideoPreviewStrip.index(1, count: 2) == 1)
        let first = strip.frame(at: 0)!, last = strip.frame(at: 1)!
        precondition(first.width == 2 && last.height == 2)
        let firstPixel = NSBitmapImageRep(cgImage: first).colorAt(x: 0, y: 0)!
        let lastPixel = NSBitmapImageRep(cgImage: last).colorAt(x: 0, y: 0)!
        precondition(firstPixel.redComponent > 0.9 && lastPixel.blueComponent > 0.9)
        try Data(#"{"frameCount":3,"frameWidth":2,"frameHeight":2}"#.utf8).write(to: metadataPath)
        precondition(VideoPreviewStrip(imageURL: stripPath, metadataURL: metadataPath) == nil)
        print("Library video frames and imported preview strip validated")
        let vault = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let model = LibraryModel()
        precondition(model.vault.standardizedFileURL == vault.standardizedFileURL)
        let saved = try await VaultRPC.call("save", [
            "title": "Synthetic movie", "kind": "video", "file": movie.path
        ], vault: vault)
        let capture = try JSONDecoder().decode(Capture.self, from: saved)
        let listed = try await VaultRPC.call("list", [:], vault: vault)
        model.items = try JSONDecoder().decode([Capture].self, from: listed)
        precondition(model.items.map(\.id) == [capture.id])

        let window = NSPanel(
            contentRect: NSRect(x: -3000, y: -3000, width: 720, height: 520),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        precondition(!window.isVisible && !window.isKeyWindow)
        defer { window.contentView = nil; window.close() }

        let state = ReaderState()
        let host = NSHostingView(rootView: ReaderFixtureView(state: state, model: model, item: capture))
        window.contentView = host
        state.open = true
        let initial = try await mountedPlayer(in: host)
        precondition(initial.player.currentTime().seconds < 1)
        try await wait("initial playback") {
            initial.player.timeControlStatus == .playing && initial.player.currentTime().seconds > 0.1
        }
        if let pause = control("Pause", in: initial.view), pause.accessibilityPerformPress() {
            print("pause via AVKit accessibility action")
        } else {
            initial.player.pause()
            print("pause via mounted AVPlayer API")
        }
        try await wait("paused playback") { initial.player.timeControlStatus == .paused }
        let atFive = await initial.player.seek(to: CMTime(seconds: 5, preferredTimescale: 600),
                                               toleranceBefore: .zero, toleranceAfter: .zero)
        precondition(atFive && abs(initial.player.currentTime().seconds - 5) < 0.1)
        if let forward = control("Forward 10 seconds", in: host), forward.accessibilityPerformPress() {
            print("skip via SwiftUI accessibility action")
        } else {
            let sought = await initial.player.seek(to: CMTime(seconds: 15, preferredTimescale: 600),
                                                   toleranceBefore: .zero, toleranceAfter: .zero)
            precondition(sought)
            print("skip via mounted AVPlayer API")
        }
        try await wait("paused at 15 seconds") {
            abs(initial.player.currentTime().seconds - 15) < 0.2 && initial.player.rate == 0
        }
        precondition(initial.player.timeControlStatus == .paused)
        print("first reader paused at \(initial.player.currentTime().seconds) seconds")

        state.open = false
        try await wait("reader unmounted") {
            host.layoutSubtreeIfNeeded()
            return playerView(in: host) == nil && initial.view.player == nil && initial.player.rate == 0
        }
        precondition(!window.isVisible && !window.isKeyWindow)
        state.open = true
        let reopened = try await mountedPlayer(in: host)
        precondition(reopened.view !== initial.view && reopened.player !== initial.player)
        let reopenedStart = reopened.player.currentTime().seconds
        precondition(reopenedStart >= 0 && reopenedStart < 0.5)
        try await wait("reopened autoplay") {
            reopened.player.timeControlStatus == .playing && reopened.player.currentTime().seconds > reopenedStart + 0.1
        }
        precondition(!window.isVisible && !window.isKeyWindow)
        print("reopened reader started at \(reopenedStart) seconds and advanced to \(reopened.player.currentTime().seconds) while playing")
        state.open = false
        try await wait("reopened reader unmounted") {
            host.layoutSubtreeIfNeeded()
            return playerView(in: host) == nil && reopened.view.player == nil && reopened.player.rate == 0
        }

        // Preserve the direct skip and clamp checks when hidden-window actions are unavailable.
        let playback = MediaPlayback(file: movie, autoplay: false)
        try await wait("skip fixture ready") { playback.player.currentItem?.status == .readyToPlay }
        let atFiveForSkip = await playback.player.seek(to: CMTime(seconds: 5, preferredTimescale: 600),
                                                     toleranceBefore: .zero, toleranceAfter: .zero)
        precondition(atFiveForSkip)
        playback.skip(10)
        try await wait("ten-second skip") { abs(playback.player.currentTime().seconds - 15) < 0.2 }
        precondition(playback.player.rate == 0)
        playback.skip(-100)
        try await wait("clamp to start") { playback.player.currentTime().seconds < 0.2 }
        playback.skip(100)
        try await wait("clamp to end") { abs(playback.player.currentTime().seconds - duration) < 0.2 }
        precondition(MediaPlayback.time(65) == "1:05")

        let peek = MediaPlayback(file: movie, autoplay: true, loopMuted: true)
        precondition(peek.player.isMuted && peek.player is AVQueuePlayer)
        try await wait("Peek autoplay") { peek.player.timeControlStatus == .playing }
        let endpoint = duration - 0.25
        let seeked = await peek.player.seek(to: CMTime(seconds: endpoint, preferredTimescale: 600),
                                           toleranceBefore: .zero, toleranceAfter: .zero)
        precondition(seeked)
        try await wait("Peek video looped") { peek.player.currentTime().seconds < 2 }
        peek.player.pause()

        let audio = movie.deletingLastPathComponent().appendingPathComponent("waveform.caf")
        let format = AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1)!
        let samples = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8_000)!
        samples.frameLength = 8_000
        for index in 0..<8_000 { samples.floatChannelData![0][index] = index < 4_000 ? 0.1 : 0.7 }
        do {
            let output = try AVAudioFile(forWriting: audio, settings: format.settings)
            try output.write(from: samples)
        }
        let levels = PeekAudioWaveform.sample(audio, bars: 16)
        precondition(levels.count == 16 && levels.first! < 0.2 && levels.last! > 0.6)
        precondition(PeekAudioWaveform.sample(audio.appendingPathExtension("missing"), bars: 16).isEmpty)
        print("Peek video looped muted and the audio waveform distinguished quiet and loud segments.")
    }

    @MainActor private static func mountedPlayer(in host: NSView) async throws -> (view: AVPlayerView, player: AVPlayer) {
        try await wait("AVKit view mounted") {
            host.layoutSubtreeIfNeeded()
            return playerView(in: host)?.player != nil
        }
        let view = playerView(in: host)!
        return (view, view.player!)
    }

    private static func playerView(in view: NSView) -> AVPlayerView? {
        (view as? AVPlayerView) ?? view.subviews.lazy.compactMap { playerView(in: $0) }.first
    }

    @MainActor private static func control(
        _ title: String, in element: Any, depth: Int = 0
    ) -> (any NSAccessibilityProtocol)? {
        guard depth < 32, let ax = element as? any NSAccessibilityProtocol else { return nil }
        if ax.accessibilityLabel() == title { return ax }
        return ax.accessibilityChildren()?.lazy.compactMap {
            control(title, in: $0, depth: depth + 1)
        }.first
    }

    @MainActor private static func wait(_ label: String, until predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(8)
        while !predicate() {
            guard ContinuousClock.now < deadline else { throw LibraryFailure("Timed out: \(label)") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}

@MainActor
private final class ReaderState: ObservableObject {
    @Published var open = false
}

private struct ReaderFixtureView: View {
    @ObservedObject var state: ReaderState
    let model: LibraryModel
    let item: Capture

    var body: some View {
        if state.open {
            CaptureReader(item: item).environmentObject(model)
        } else {
            Color.clear
        }
    }
}
