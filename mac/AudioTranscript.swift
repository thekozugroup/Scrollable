import Speech
import SwiftUI

struct AudioTranscript: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    @AppStorage("voice.locale") private var voiceLocale = ""
    @AppStorage(VoiceTranscriptionMode.preference) private var voiceMode = VoiceTranscriptionMode.onDevice
    @AppStorage(VoiceTranscriptionMode.cloudLanguagePreference) private var cloudLanguage = ""
    @AppStorage(LocalVoiceModel.preference) private var localModelName = ""
    @AppStorage(LocalVoiceModel.languagePreference) private var localLanguage = ""
    @State private var confirmUpload = false
    @State private var transcriptionTask: Task<Void, Never>?
    @State private var recognition: SFSpeechRecognitionTask?
    @State private var proposed: VoiceTranscriptDraft?
    @State private var savedBody: String?
    @State private var message: String?
    @State private var busy = false
    @State private var session = UUID()

    private var isVoiceNote: Bool { item.kind.lowercased() == "voicenote" }
    private var transcript: String { savedBody ?? item.body }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isVoiceNote {
                ScrollView {
                    Text(transcript.isEmpty ? "No transcript was saved." : transcript)
                        .foregroundStyle(transcript.isEmpty ? .secondary : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack {
                Button(isVoiceNote ? (transcript.isEmpty ? "Transcribe" : "Re-transcribe") : "Transcribe on This Mac",
                       systemImage: "waveform") {
                    if isVoiceNote && voiceMode == .cloud { confirmUpload = true }
                    else { begin(.onDevice) }
                }
                .disabled(busy || item.file == nil || item.trashed)
                if busy { ProgressView().controlSize(.small) }
                if let proposed {
                    Button(isVoiceNote && !transcript.isEmpty ? "Replace Transcript" : "Save Transcript") {
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                savedBody = try await proposed.save(to: model)
                                self.proposed = nil
                                message = "Transcript saved."
                            } catch { message = error.localizedDescription }
                        }
                    }.disabled(busy)
                    Button("Discard") { self.proposed = nil }.disabled(busy)
                }
            }
            if let proposed { Text(proposed.text).textSelection(.enabled) }
            if let message { Text(message).foregroundStyle(.secondary) }
        }
        .padding(8)
        .task {
            let token = session
            if let data = try? await VaultRPC.call("read", ["id": item.id], vault: model.vault),
               let capture = try? JSONDecoder().decode(Capture.self, from: data),
               session == token, !Task.isCancelled {
                savedBody = capture.body
            }
        }
        .alert("Send this recording to OpenAI?", isPresented: $confirmUpload) {
            Button("Cancel", role: .cancel) {}
            Button("Transcribe") { if voiceMode == .cloud { begin(.cloud) } }
        } message: {
            Text("Scrollable sends this saved recording to api.openai.com using your connected OpenAI account.")
        }
        .onChange(of: item.body) { _, _ in savedBody = nil }
        .onDisappear {
            session = UUID()
            transcriptionTask?.cancel()
            transcriptionTask = nil
            recognition?.cancel()
            recognition = nil
            busy = false
        }
    }

    private func begin(_ mode: VoiceTranscriptionMode) {
        guard let path = item.file else { return }
        busy = true
        message = nil
        proposed = nil
        let token = UUID()
        session = token
        let target = model.vault
        let library = model.spaceDragLibrary
        let recording = URL(fileURLWithPath: path)
        let localModel = LocalVoiceModel(rawValue: localModelName) ?? LocalVoiceModel.selection()

        @MainActor func checkSession() throws {
            guard session == token, model.vault == target, model.spaceDragLibrary == library else {
                throw CancellationError()
            }
            try Task.checkCancellation()
        }
        @MainActor func loadRecording() async throws -> Capture {
            let saved = try await VoiceTranscriptDraft.readRecording(id: item.id, path: path, vault: target)
            try checkSession()
            guard saved.kind == item.kind else {
                throw LibraryFailure("The recording changed. Reopen it before transcribing.")
            }
            return saved
        }
        @MainActor func finish(_ text: String, original: String) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty {
                message = "No speech detected."
            } else {
                proposed = VoiceTranscriptDraft(text: text, original: original, id: item.id, path: path,
                                               vault: target, library: library)
            }
        }
        transcriptionTask = Task {
            do {
                let saved = try await loadRecording()
                savedBody = saved.body
                if mode == .cloud {
                    let text = try await mode.transcribe(recording, vault: target, localeName: cloudLanguage) {
                        _ = try await loadRecording()
                        guard UserDefaults.standard.string(forKey: VoiceTranscriptionMode.preference) == mode.rawValue
                        else { throw CancellationError() }
                    }
                    try checkSession()
                    finish(text, original: saved.body)
                } else if isVoiceNote && localModel != .appleSpeech {
                    let text = try await mode.transcribe(recording, vault: target, localeName: localLanguage, localModel: localModel) {}
                    try checkSession()
                    finish(text, original: saved.body)
                } else {
                    beginOnDevice(recording: recording, token: token) { finish($0, original: saved.body) }
                    return
                }
            } catch is CancellationError {
            } catch {
                if session == token { message = error.localizedDescription }
            }
            if session == token {
                busy = false
                transcriptionTask = nil
            }
        }
    }

    private func beginOnDevice(recording: URL, token: UUID, finish: @escaping (String) -> Void) {
        transcriptionTask = nil
        let locale = voiceLocale.isEmpty ? Locale.current : Locale(identifier: voiceLocale)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition,
              recognizer.isAvailable else {
            busy = false
            message = "On-device transcription is unavailable for the current language."
            return
        }
        SFSpeechRecognizer.requestAuthorization { permission in
            Task { @MainActor in
                guard session == token else { return }
                guard permission == .authorized else {
                    busy = false
                    message = "Speech Recognition access is required to transcribe."
                    return
                }
                let request = SFSpeechURLRecognitionRequest(url: recording)
                request.requiresOnDeviceRecognition = true
                request.shouldReportPartialResults = false
                recognition = recognizer.recognitionTask(with: request) { result, error in
                    Task { @MainActor in
                        guard session == token else { return }
                        if let error {
                            message = error.localizedDescription
                        } else if let result, result.isFinal {
                            finish(result.bestTranscription.formattedString)
                        } else { return }
                        busy = false
                        recognition = nil
                    }
                }
            }
        }
    }
}

struct VoiceTranscriptDraft {
    let text: String
    let original: String
    let id: String
    let path: String
    let vault: URL
    let library: UUID

    static func readRecording(id: String, path: String, vault: URL) async throws -> Capture {
        let data = try await VaultRPC.call("agent_read", ["id": id], vault: vault)
        let saved = try JSONDecoder().decode(Capture.self, from: data)
        guard !saved.trashed, saved.file == path else {
            throw LibraryFailure("The recording changed. Reopen it before transcribing.")
        }
        return saved
    }

    @MainActor func save(to model: LibraryModel) async throws -> String {
        guard model.vault == vault, model.spaceDragLibrary == library else {
            throw LibraryFailure("The active library changed.")
        }
        let saved = try await Self.readRecording(id: id, path: path, vault: vault)
        guard model.vault == vault, model.spaceDragLibrary == library else {
            throw LibraryFailure("The active library changed.")
        }
        guard saved.body == original, let version = saved.version else {
            throw LibraryFailure("The recording or transcript changed. Reopen the recording before saving.")
        }
        let append = saved.kind.lowercased() != "voicenote" && !original.isEmpty
        let body = append ? original + "\n\n" + text : text
        _ = try await VaultRPC.call("agent_update", ["id": id, "if_version": version, "body": body], vault: vault)
        if model.vault == vault, model.spaceDragLibrary == library { model.refresh() }
        return body
    }
}
