import AVKit
import SwiftUI

struct ReaderMedia: View {
    let file: URL
    let audioOnly: Bool
    @State private var rate: Float = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Playback Speed", selection: $rate) {
                ForEach([Float(0.5), 0.75, 1, 1.25, 1.5, 2], id: \.self) { speed in
                    Text("\(speed.formatted())×").tag(speed)
                }
            }
            .fixedSize()
            ReaderMediaPlayer(file: file, audioOnly: audioOnly, rate: rate)
        }
    }
}

private struct ReaderMediaPlayer: NSViewRepresentable {
    let file: URL
    let audioOnly: Bool
    let rate: Float

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        // The reader provides a speed picker for both AVKit control layouts.
        view.speeds = []
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != file {
            view.player?.pause()
            view.player = AVPlayer(url: file)
        }
        view.controlsStyle = audioOnly ? .inline : .floating
        if let player = view.player, player.defaultRate != rate {
            let playing = player.rate != 0
            player.defaultRate = rate
            if playing { player.rate = rate }
        }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}
