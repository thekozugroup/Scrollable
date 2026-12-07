import AVKit
import SwiftUI

@MainActor
final class MediaPlayback: ObservableObject {
    let player: AVPlayer
    @Published private(set) var current: Double = 0
    @Published private(set) var duration: Double = 0
    private var observer: Any?
    private var looper: AVPlayerLooper?

    init(file: URL, autoplay: Bool, loopMuted: Bool = false) {
        if loopMuted {
            let queue = AVQueuePlayer()
            queue.isMuted = true
            player = queue
            looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: file))
        } else {
            player = AVPlayer(url: file)
        }
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        if autoplay { player.play() }
    }
    func refresh() {
        let position = player.currentTime().seconds
        let length = player.currentItem?.duration.seconds ?? 0
        current = position.isFinite ? max(0, position) : 0
        duration = length.isFinite ? max(0, length) : 0
    }
    func skip(_ offset: Double) {
        refresh()
        guard duration > 0 else { return }
        let target = max(0, min(duration, current + offset))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    static func time(_ seconds: Double) -> String {
        let value = seconds.isFinite ? Int(max(0, seconds)) : 0
        return String(format: "%d:%02d", value / 60, value % 60)
    }
    deinit {
        if let observer { player.removeTimeObserver(observer) }
        player.pause()
        looper?.disableLooping()
    }
}

struct ReaderMedia: View {
    let file: URL
    let audioOnly: Bool
    let vault: URL
    let captureID: String
    var loopMuted = false

    var body: some View {
        MediaPlaybackView(file: file, audioOnly: audioOnly, loopMuted: loopMuted)
            .id("\(vault.path)\0\(captureID)\0\(file.path)\0\(loopMuted)")
    }
}

private struct MediaPlaybackView: View {
    let audioOnly: Bool
    @StateObject private var playback: MediaPlayback

    init(file: URL, audioOnly: Bool, loopMuted: Bool) {
        self.audioOnly = audioOnly
        _playback = StateObject(wrappedValue: MediaPlayback(file: file, autoplay: !audioOnly, loopMuted: loopMuted))
    }
    var body: some View {
        VStack {
            ReaderMediaPlayer(player: playback.player, audioOnly: audioOnly)
            HStack {
                Button("Back 15 seconds", systemImage: "gobackward.15") { playback.skip(-15) }
                Text("\(MediaPlayback.time(playback.current)) / \(MediaPlayback.time(playback.duration))")
                    .monospacedDigit()
                Button("Forward 10 seconds", systemImage: "goforward.10") { playback.skip(10) }
            }.labelStyle(.iconOnly)
        }
    }
}

private struct ReaderMediaPlayer: NSViewRepresentable {
    let player: AVPlayer
    let audioOnly: Bool
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.speeds = []
        view.showsFullScreenToggleButton = !audioOnly
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.player = player
        view.controlsStyle = audioOnly ? .inline : .floating
        view.showsFullScreenToggleButton = !audioOnly
    }
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}
