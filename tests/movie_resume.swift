import Foundation
import AVFoundation
import CoreVideo

@main
struct MovieResumeFixture {
    static func main() async throws {
        precondition(CommandLine.arguments.count == 3)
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
        let playback = await MediaPlayback(file: movie, autoplay: true)
        let player = await playback.player
        precondition(player.rate > 0 || player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
        for _ in 0..<100 where player.currentItem?.status != .readyToPlay {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        precondition(player.currentItem?.status == .readyToPlay)
        let ok = await player.seek(to: CMTime(seconds: 5, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        precondition(ok)
        player.pause()
        await playback.skip(10)
        try await Task.sleep(nanoseconds: 300_000_000)
        precondition(abs(player.currentTime().seconds - 15) < 0.2 && player.rate == 0)
        await playback.skip(-15)
        try await Task.sleep(nanoseconds: 300_000_000)
        precondition(player.currentTime().seconds < 0.2 && player.rate == 0)
        await playback.skip(-15)
        try await Task.sleep(nanoseconds: 300_000_000)
        precondition(player.currentTime().seconds < 0.2)
        await playback.skip(100)
        try await Task.sleep(nanoseconds: 300_000_000)
        precondition(abs(player.currentTime().seconds - duration) < 0.2)
        let reopened = await MediaPlayback(file: movie, autoplay: true)
        let fresh = await reopened.player
        precondition(fresh.currentTime().seconds < 0.2)
        precondition(fresh.rate > 0 || fresh.timeControlStatus == .waitingToPlayAtSpecifiedRate)
        let formatted = await MediaPlayback.time(65)
        precondition(formatted == "1:05")
        print("movie autoplay, paused skips, bounds and fresh reopen passed")
    }
}
