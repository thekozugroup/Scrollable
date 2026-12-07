import AppKit
import AVFoundation

@main
struct AudioCompatibilityFixture {
    @MainActor
    static func main() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let model = LibraryModel(vault: directory.appendingPathComponent("vault", isDirectory: true))
        let original = directory.appendingPathComponent("original.aiff")
        let imported = directory.appendingPathComponent("imported.aiff")
        let format = AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 800)!
        buffer.frameLength = 800
        for index in 0..<800 {
            buffer.floatChannelData![0][index] = Float(sin(Double(index) * 0.1)) * 0.08
        }
        do {
            let file = try AVAudioFile(forWriting: original, settings: format.settings)
            try file.write(from: buffer)
        }
        try FileManager.default.copyItem(at: original, to: imported)

        let transcript = "Previously saved transcript"
        let note = "Previously saved note"
        let data = try await VaultRPC.call("save", ["title": "Archived recording", "kind": "voiceNote",
                                                   "body": transcript, "file": original.path], vault: model.vault)
        let saved = try JSONDecoder().decode(Capture.self, from: data)
        try await model.saveUserNote(note, prior: nil, id: saved.id, in: model.vault, library: model.spaceDragLibrary)
        await model.importFiles([imported], filePickerSource: true).value

        let listing = try await VaultRPC.call("list", ["scope": "all"], vault: model.vault)
        let captures = try JSONDecoder().decode([Capture].self, from: listing)
        let recording = captures.first { $0.id == saved.id }
        let audio = captures.first { $0.kind == "audio" }
        precondition(recording?.kind == "voiceNote" && recording?.body == transcript && recording?.user_note == note)
        guard let recordingFile = recording?.file, let audioFile = audio?.file else {
            throw LibraryFailure("An audio attachment was missing.")
        }
        let originalData = try Data(contentsOf: original)
        let recordingData = try Data(contentsOf: URL(fileURLWithPath: recordingFile))
        let importedData = try Data(contentsOf: URL(fileURLWithPath: audioFile))
        precondition(recordingData == originalData && importedData == originalData)
        print("Existing voice note, transcript, and note survived alongside a generic audio import.")
    }
}
