import Foundation
import Speech

enum VoiceTranscriptionMode: String {
    static let preference = "voice.transcriptionMode"
    static let cloudLanguagePreference = "voice.cloudLanguage"
    static let cloudLanguages = ["en", "es", "fr", "de", "hi"]
    case onDevice, cloud

    @MainActor func transcribe(_ url: URL, vault: URL, localeName: String,
                               checkCloudConsent: @escaping @MainActor () async throws -> Void) async throws -> String {
        if self == .cloud {
            let language = Self.cloudLanguages.contains(localeName) ? localeName : nil
            return try await AIProvider.transcribeVoice(url, vault: vault, language: language,
                                                       checkConsent: checkCloudConsent)
        }
        let locale = localeName.isEmpty ? Locale.current : Locale(identifier: localeName)
        return try await OnDeviceVoiceTranscriber().transcribe(url, locale: locale)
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
