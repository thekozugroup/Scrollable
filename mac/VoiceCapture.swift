import AppKit
import AVFoundation
import SwiftUI

@MainActor
protocol VoiceRecorder: AnyObject {
    var currentTime: TimeInterval { get }
    func record() -> Bool
    func pause()
    func stop()
}

extension AVAudioRecorder: VoiceRecorder {}

@MainActor
final class VoiceCaptureSession: NSObject, ObservableObject, AVAudioRecorderDelegate {
    enum Phase: Equatable {
        case preparing, denied, restricted, recording, paused, saving, saveFailed, failed, closed
    }

    enum Access { case allowed, denied, restricted }

    @Published private(set) var phase = Phase.preparing
    @Published private(set) var failure: String?
    let url: URL
    private let importFile: (URL) async throws -> Void
    private let authorize: () async -> Access
    private let makeRecorder: (() throws -> any VoiceRecorder)?
    private var recorder: (any VoiceRecorder)?
    private var pausedDuration: TimeInterval = 0
    private var preparation = 0

    var duration: TimeInterval {
        switch phase {
        case .recording: return max(pausedDuration, recorder?.currentTime ?? 0)
        case .paused, .saving, .saveFailed: return pausedDuration
        default: return 0
        }
    }

    init(url: URL, authorize: @escaping () async -> Access = VoiceCaptureSession.microphoneAccess,
         makeRecorder: (() throws -> any VoiceRecorder)? = nil,
         importFile: @escaping (URL) async throws -> Void) {
        self.url = url
        self.authorize = authorize
        self.makeRecorder = makeRecorder
        self.importFile = importFile
    }

    private static func microphoneAccess() async -> Access {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .allowed
        case .restricted: return .restricted
        case .denied: return .denied
        case .notDetermined:
            if await AVCaptureDevice.requestAccess(for: .audio) { return .allowed }
            return AVCaptureDevice.authorizationStatus(for: .audio) == .restricted ? .restricted : .denied
        @unknown default: return .restricted
        }
    }

    convenience init(url: URL, model: LibraryModel) {
        let vault = model.vault
        let space = model.space
        let library = model.spaceDragLibrary
        self.init(url: url) { url in
            var fields = try await ContentExtraction.fields(for: url)
            fields["space"] = space
            let data = try await VaultRPC.call("save_voice", fields, vault: vault)
            guard let saved = try? JSONDecoder().decode(Capture.self, from: data) else {
                model.error = "Voice recording saved, but automatic transcription could not start."
                return
            }
            let auto = UserDefaults.standard.bool(forKey: VoiceTranscription.preference)
            let mode = UserDefaults.standard.string(forKey: VoiceTranscriptionMode.preference)
                .flatMap(VoiceTranscriptionMode.init(rawValue:)) ?? .onDevice
            let localModel = LocalVoiceModel.selection()
            let languagePreference = mode == .cloud ? VoiceTranscriptionMode.cloudLanguagePreference :
                (localModel == .appleSpeech ? LocalVoiceModel.legacyPreference : LocalVoiceModel.languagePreference)
            let localeName = UserDefaults.standard.string(forKey: languagePreference) ?? ""
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let version = object?["version"] as? Int
            model.didCapture(data, in: vault, library: library, persistent: true, suggest: false)
            guard auto else { return }
            guard let version, let file = saved.file else {
                model.error = "Voice recording saved, but automatic transcription could not start."
                return
            }
            Task { @MainActor in
                do {
                    try await VoiceTranscription().run(id: saved.id, vault: vault, audio: URL(fileURLWithPath: file), version: version,
                        transcribe: { audio in
                            try await mode.transcribe(audio, vault: vault, localeName: localeName, localModel: localModel) {
                                guard model.spaceDragLibrary == library,
                                      UserDefaults.standard.bool(forKey: VoiceTranscription.preference),
                                      UserDefaults.standard.string(forKey: VoiceTranscriptionMode.preference) == mode.rawValue
                                else { throw CancellationError() }
                            }
                        },
                        save: { id, vault, version, text in
                            _ = try await VaultRPC.call("agent_update", ["id": id, "if_version": version, "body": text], vault: vault)
                        })
                    if vault == model.vault { model.refresh() }
                } catch is CancellationError {
                    return
                } catch {
                    model.error = "Voice recording saved. Automatic transcription did not complete: \(error.localizedDescription) Open the recording to try again."
                }
                model.queueAutomaticAI([saved.id], in: vault, library: library)
            }
        }
    }

    func prepare() async {
        guard phase == .preparing || phase == .denied || phase == .restricted || phase == .failed else { return }
        preparation += 1
        let request = preparation
        phase = .preparing
        failure = nil
        let access = await authorize()
        guard phase == .preparing, preparation == request else { return }
        switch access {
        case .denied: phase = .denied; return
        case .restricted: phase = .restricted; return
        case .allowed: break
        }
        do {
            if let makeRecorder { start(try makeRecorder()); return }
            let live = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ])
            live.delegate = self
            start(live)
        } catch {
            fail(error.localizedDescription)
        }
    }

    func start(_ recorder: any VoiceRecorder) {
        guard phase == .preparing else { return }
        self.recorder = recorder
        guard recorder.record() else { fail("Could not start recording."); return }
        phase = .recording
    }

    func togglePause() {
        guard let recorder else { return }
        switch phase {
        case .recording:
            pausedDuration = duration
            recorder.pause()
            phase = .paused
        case .paused:
            guard recorder.record() else { fail("Could not resume recording."); return }
            phase = .recording
        default: break
        }
    }

    func save() {
        guard phase == .recording || phase == .paused, let recorder else { return }
        pausedDuration = duration
        guard pausedDuration > 0 else { return }
        phase = .saving
        recorder.stop()
    }

    func discard() {
        guard phase != .saving, phase != .closed else { return }
        preparation += 1
        phase = .closed
        recorder?.stop()
        recorder = nil
        try? FileManager.default.removeItem(at: url)
    }

    func finish(successfully: Bool) {
        guard phase == .saving else {
            if phase == .recording || phase == .paused { fail("Recording ended before it could be saved.") }
            return
        }
        guard successfully else { fail("Could not finish recording."); return }
        guard recorder != nil else { return }
        recorder = nil
        importRecording()
    }

    func retrySave() {
        guard phase == .saveFailed else { return }
        phase = .saving
        failure = nil
        importRecording()
    }

    private func importRecording() {
        Task {
            do {
                try await importFile(url)
            } catch {
                failure = "Could not save the recording. \(error.localizedDescription)"
                phase = .saveFailed
                return
            }
            try? FileManager.default.removeItem(at: url)
            phase = .closed
        }
    }

    private func fail(_ message: String) {
        phase = .failed
        failure = message
        recorder?.stop()
        recorder = nil
        pausedDuration = 0
        try? FileManager.default.removeItem(at: url)
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.recorder === recorder else { return }
            self.finish(successfully: flag)
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        let message = error?.localizedDescription ?? "Could not encode the recording."
        Task { @MainActor [weak self] in
            guard let self, self.recorder === recorder else { return }
            self.fail(message)
        }
    }
}

struct VoiceCaptureControls: View {
    @ObservedObject var session: VoiceCaptureSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                if session.phase == .recording || session.phase == .paused || session.phase == .saveFailed {
                    let seconds = Int(session.duration)
                    Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                        .font(.system(size: 28, design: .monospaced))
                        .accessibilityLabel("Recorded duration")
                }
                if let failure = session.failure { Text(failure).foregroundStyle(.secondary) }
                if session.phase == .denied {
                    Text("Allow Scrollable in System Settings → Privacy & Security → Microphone, then retry.")
                        .foregroundStyle(.secondary)
                    Link("Open Microphone Settings", destination: URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                }
                if session.phase == .restricted {
                    Text("Microphone access is restricted on this Mac. Check device or parental controls, then retry.")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Discard", systemImage: "xmark") { session.discard() }
                        .keyboardShortcut(.cancelAction)
                        .disabled(session.phase == .saving)
                    Spacer()
                    if session.phase == .saveFailed {
                        Button("Retry Save", systemImage: "checkmark") { session.retrySave() }
                            .keyboardShortcut(.return, modifiers: .command)
                    } else if session.phase == .denied || session.phase == .restricted || session.phase == .failed {
                        Button("Retry") { Task { await session.prepare() } }
                    } else {
                        Button(session.phase == .paused ? "Resume" : "Pause",
                               systemImage: session.phase == .paused ? "play" : "pause") {
                            session.togglePause()
                        }
                        .disabled(session.phase != .recording && session.phase != .paused)
                        Button("Save", systemImage: "checkmark") { session.save() }
                            .keyboardShortcut(.return, modifiers: .command)
                            .disabled((session.phase != .recording && session.phase != .paused) || session.duration <= 0)
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 365)
    }

    private var title: String {
        switch session.phase {
        case .preparing: return "Preparing microphone…"
        case .denied: return "Microphone access is off"
        case .restricted: return "Microphone access is restricted"
        case .recording: return "Recording voice"
        case .paused: return "Recording paused"
        case .saving: return "Saving recording…"
        case .saveFailed: return "Recording not saved"
        case .failed: return "Recording failed"
        case .closed: return "Voice capture"
        }
    }
}

@MainActor
final class VoiceCaptureWindow: NSObject, NSWindowDelegate {
    private static var active: VoiceCaptureWindow?
    private let panel: NSPanel
    private let session: VoiceCaptureSession
    private var observation: Task<Void, Never>?

    static func open(model: LibraryModel) {
        if let active { active.show(); return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("scrollable-\(UUID().uuidString).m4a")
        let session = VoiceCaptureSession(url: url, model: model)
        let controller = VoiceCaptureWindow(session: session)
        active = controller
        controller.show()
        Task { await session.prepare() }
    }

    private init(session: VoiceCaptureSession) {
        self.session = session
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 365, height: 150),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.title = "Voice Capture"
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: VoiceCaptureControls(session: session))
        panel.center()
        observation = Task { [weak self] in
            for await phase in session.$phase.values where phase == .closed {
                await Task.yield()
                self?.panel.close()
                break
            }
        }
    }

    private func show() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { session.phase != .saving }

    func windowWillClose(_ notification: Notification) {
        session.discard()
        observation?.cancel()
        Self.active = nil
    }
}
