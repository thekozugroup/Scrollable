import Speech
import SwiftUI

struct AudioTranscript: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    @AppStorage("voice.locale") private var voiceLocale = ""
    @State private var recognition: SFSpeechRecognitionTask?
    @State private var proposed: String?
    @State private var message: String?
    @State private var busy = false
    @State private var session = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Transcribe on This Mac", systemImage: "waveform") {
                    begin()
                }
                .disabled(busy || item.file == nil)
                if busy { ProgressView().controlSize(.small) }
                if let proposed, !proposed.isEmpty {
                    Button("Save Transcript") {
                        let existing = item.body
                        let body = existing.isEmpty ? proposed : existing + "\n\n" + proposed
                        busy = true
                        Task {
                            do {
                                try await model.persistDraft(["body": body], id: item.id)
                                self.proposed = nil
                                message = "Transcript saved."
                            } catch { message = error.localizedDescription }
                            busy = false
                        }
                    }.disabled(busy)
                }
            }
            if let proposed { Text(proposed).textSelection(.enabled) }
            if let message { Text(message).foregroundStyle(.secondary) }
        }
        .padding(8)
        .onDisappear {
            session = UUID()
            recognition?.cancel()
            recognition = nil
        }
    }

    private func begin() {
        guard let path = item.file else { return }
        let locale = voiceLocale.isEmpty ? Locale.current : Locale(identifier: voiceLocale)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            message = "On-device transcription is unavailable for the current language."
            return
        }
        busy = true
        message = nil
        proposed = nil
        let token = UUID()
        session = token
        SFSpeechRecognizer.requestAuthorization { permission in
            Task { @MainActor in
                guard session == token else { return }
                guard permission == .authorized else {
                    busy = false
                    message = "Speech Recognition access is required to transcribe."
                    return
                }
                let request = SFSpeechURLRecognitionRequest(url: URL(fileURLWithPath: path))
                request.requiresOnDeviceRecognition = true
                request.shouldReportPartialResults = false
                recognition = recognizer.recognitionTask(with: request) { result, error in
                    Task { @MainActor in
                        guard session == token else { return }
                        if let error {
                            message = error.localizedDescription
                        } else if let result, result.isFinal {
                            proposed = result.bestTranscription.formattedString
                            if proposed?.isEmpty == true { message = "No speech detected." }
                        } else { return }
                        busy = false
                        recognition = nil
                    }
                }
            }
        }
    }
}
