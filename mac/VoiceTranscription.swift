import AVFoundation
import Foundation
import Speech

enum VoiceTranscriptionMode: String {
    static let preference = "voice.transcriptionMode"
    static let cloudLanguagePreference = "voice.cloudLanguage"
    static let cloudLanguages = ["en", "es", "fr", "de", "hi"]
    case onDevice, cloud

    @MainActor func transcribe(_ url: URL, vault: URL, localeName: String,
                               localModel: LocalVoiceModel = .appleSpeech,
                               checkCloudConsent: @escaping @MainActor () async throws -> Void) async throws -> String {
        if self == .cloud {
            let language = Self.cloudLanguages.contains(localeName) ? localeName : nil
            return try await AIProvider.transcribeVoice(url, vault: vault, language: language,
                                                       checkConsent: checkCloudConsent)
        }
        if localModel != .appleSpeech {
            guard let weights = LocalVoiceModels.shared.installed(localModel) else {
                throw LibraryFailure("Download \(localModel.title) in Voice settings.")
            }
            return try await LocalVoiceInference.transcribe(url, weights: weights, language: localModel.language(localeName))
        }
        let locale = localeName.isEmpty ? Locale.current : Locale(identifier: localeName)
        return try await OnDeviceVoiceTranscriber().transcribe(url, locale: locale)
    }
}

enum LocalVoiceInference {
    static func transcribe(_ audio: URL, weights: URL, language: String, helper: URL = VaultRPC.helper) async throws -> String {
        let cancellation = VaultRPC.ProcessCancellation()
        let job = Task.detached(priority: .userInitiated) {
            let recording = try AVAudioFile(forReading: audio)
            guard recording.length > 0, recording.fileFormat.sampleRate > 0,
                  Double(recording.length) / recording.fileFormat.sampleRate <= 30 * 60 else {
                throw LibraryFailure("Local model transcription requires a recording of up to 30 minutes.")
            }
            let files = FileManager.default
            let work = files.temporaryDirectory.appendingPathComponent("scrollable-transcription-\(UUID().uuidString)", isDirectory: true)
            try files.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? files.removeItem(at: work) }
            let wave = work.appendingPathComponent("speech.wav")
            try run(URL(fileURLWithPath: "/usr/bin/afconvert"),
                    [audio.path, wave.path, "-f", "WAVE", "-d", "LEI16@16000", "-c", "1"], cancellation: cancellation)
            return try run(helper, ["voice-local", weights.path, wave.path, language], cancellation: cancellation)
        }
        return try await withTaskCancellationHandler {
            let text = try await job.value
            try Task.checkCancellation()
            return text
        } onCancel: {
            cancellation.cancel()
        }
    }

    @discardableResult
    private static func run(_ executable: URL, _ arguments: [String], cancellation: VaultRPC.ProcessCancellation) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try cancellation.launch(process)
        let bytes = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw LibraryFailure("On-device transcription could not read this recording or model.") }
        return String(decoding: bytes, as: UTF8.self)
    }
}

@MainActor
final class VoiceTranscription {
    static let preference = "voice.autoTranscribe"
    private static var started = Set<String>()

    // The caller supplies the saved capture's revision, read before recognition starts.
    func run(id: String, vault: URL, audio: URL, version: Int,
             transcribe: (URL) async throws -> String,
             save: (String, URL, Int, String) async throws -> Void) async throws {
        let key = "\(vault.standardizedFileURL.path)\u{0}\(id)"
        guard Self.started.insert(key).inserted else { return }
        let text = try await transcribe(audio).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw LibraryFailure("No speech was detected.") }
        try Task.checkCancellation()
        try await save(id, vault, version, text)
    }
}

@MainActor
final class OnDeviceVoiceTranscriber {
    private var task: SFSpeechRecognitionTask?

    func transcribe(_ url: URL, locale: Locale) async throws -> String {
        try Task.checkCancellation()
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition,
              recognizer.isAvailable else { throw LibraryFailure("On-device transcription is unavailable for this language.") }
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard authorization == .authorized else { throw LibraryFailure("Speech Recognition permission is off.") }
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            var completed = false
            let request = SFSpeechURLRecognitionRequest(url: url)
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = false
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard !completed else { return }
                    if let error {
                        completed = true
                        self?.task = nil
                        continuation.resume(throwing: error)
                    } else if let result, result.isFinal {
                        completed = true
                        self?.task = nil
                        continuation.resume(returning: result.bestTranscription.formattedString)
                    }
                }
            }
        }
    }
}
