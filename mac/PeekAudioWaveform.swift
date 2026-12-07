import AVFoundation
import SwiftUI

struct PeekAudioWaveform: View {
    let file: URL
    @State private var levels: [Float]?

    var body: some View {
        Group {
            if let levels, !levels.isEmpty {
                GeometryReader { geometry in
                    Path { path in
                        let step = geometry.size.width / CGFloat(levels.count)
                        let center = geometry.size.height / 2
                        for (index, level) in levels.enumerated() {
                            let x = (CGFloat(index) + 0.5) * step
                            let half = max(1, center * CGFloat(level))
                            path.move(to: CGPoint(x: x, y: center - half))
                            path.addLine(to: CGPoint(x: x, y: center + half))
                        }
                    }.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .frame(height: 90)
                .accessibilityLabel("Audio waveform")
            } else if levels == nil {
                ProgressView("Loading waveform")
            } else {
                Label("Waveform unavailable", systemImage: "waveform")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: file) {
            levels = nil
            let work = Task.detached(priority: .utility) { Self.sample(file) }
            let result = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
            if !Task.isCancelled { levels = result }
        }
    }

    nonisolated static func sample(_ url: URL, bars: Int = 64) -> [Float] {
        guard bars > 0, let file = try? AVAudioFile(forReading: url), file.length > 0 else { return [] }
        let frames: AVAudioFrameCount = 512
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else { return [] }
        let step = max(1, Double(file.length) / Double(bars))
        var levels: [Float] = []
        for index in 0..<bars {
            guard !Task.isCancelled else { return [] }
            file.framePosition = min(file.length - 1, AVAudioFramePosition(Double(index) * step))
            let count = AVAudioFrameCount(min(AVAudioFramePosition(frames), file.length - file.framePosition))
            guard (try? file.read(into: buffer, frameCount: count)) != nil,
                  let channels = buffer.floatChannelData else { return [] }
            var peak: Float = 0
            for channel in 0..<Int(buffer.format.channelCount) {
                for frame in 0..<Int(buffer.frameLength) {
                    peak = max(peak, abs(channels[channel][frame]))
                }
            }
            levels.append(min(peak, 1))
        }
        return levels
    }
}
