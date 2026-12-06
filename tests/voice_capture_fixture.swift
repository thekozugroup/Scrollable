import AppKit
import AVFoundation
import SwiftUI

@main
struct VoiceCaptureFixture {
    @MainActor static func main() async throws {
        precondition(CommandLine.arguments.count == 2)
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let file = root.appendingPathComponent("synthetic.aiff")
        try makeAudio(file)
        var imports = 0
        let session = VoiceCaptureSession(url: file) { url in
            imports += 1
            precondition((try? Data(contentsOf: url).isEmpty) == false)
            try? FileManager.default.removeItem(at: url)
        }
        let recorder = SyntheticRecorder()
        session.start(recorder)
        precondition(session.phase == .recording && recorder.recordings == 1)
        recorder.currentTime = 1.25
        session.togglePause()
        precondition(session.phase == .paused && recorder.pauses == 1)
        recorder.currentTime = 0
        precondition(session.duration == 1.25)
        session.togglePause()
        recorder.currentTime = 2
        precondition(session.phase == .recording && recorder.recordings == 2 && session.duration == 2)
        session.togglePause()

        let host = NSHostingView(rootView: VoiceCaptureControls(session: session))
        let panel = NSPanel(contentRect: NSRect(x: -3000, y: -3000, width: 365, height: 150),
                            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        defer { panel.contentView = nil }
        try await Task.sleep(for: .milliseconds(100))
        host.layoutSubtreeIfNeeded()
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
            isARepeat: false, keyCode: 36)!
        precondition(host.performKeyEquivalent(with: key))
        precondition(session.phase == .saving && recorder.stops == 1 && imports == 0)
        session.discard()
        precondition(session.phase == .saving)
        session.finish(successfully: true)
        for _ in 0..<100 where session.phase != .closed { try await Task.sleep(for: .milliseconds(10)) }
        precondition(imports == 1 && session.phase == .closed && !FileManager.default.fileExists(atPath: file.path))
        precondition(!panel.isVisible && !panel.isKeyWindow)

        try makeAudio(file)
        let escaped = VoiceCaptureSession(url: file) { _ in preconditionFailure("Escape must not import") }
        let escapeRecorder = SyntheticRecorder()
        escaped.start(escapeRecorder)
        let escapeHost = NSHostingView(rootView: VoiceCaptureControls(session: escaped))
        panel.contentView = escapeHost
        escapeHost.layoutSubtreeIfNeeded()
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false, keyCode: 53)!
        precondition(escapeHost.performKeyEquivalent(with: escape))
        precondition(escaped.phase == .closed && escapeRecorder.stops == 1)
        precondition(!FileManager.default.fileExists(atPath: file.path))

        try makeAudio(file)
        let discarded = VoiceCaptureSession(url: file) { _ in preconditionFailure("Close must not import") }
        let discardedRecorder = SyntheticRecorder()
        discarded.start(discardedRecorder)
        discardedRecorder.currentTime = 1
        discarded.discard()
        discarded.finish(successfully: true)
        precondition(discarded.phase == .closed && discardedRecorder.stops == 1)
        precondition(!FileManager.default.fileExists(atPath: file.path))

        try makeAudio(file)
        let failed = VoiceCaptureSession(url: file) { _ in preconditionFailure("Failed save must not import") }
        let failedRecorder = SyntheticRecorder()
        failed.start(failedRecorder)
        failed.save()
        precondition(failed.phase == .recording && failedRecorder.stops == 0)
        failedRecorder.currentTime = 0.5
        failed.save()
        failed.finish(successfully: false)
        precondition(failed.phase == .failed && failed.failure != nil)
        precondition(!FileManager.default.fileExists(atPath: file.path))
        try await verifyPermissionLifecycle(root: root)
        if ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] != nil {
            try await verifyImportRetry(root: root)
            try await verifyAutomaticTranscription(root: root)
        }
        print("Voice fixture passed: Cmd-Return, pause/resume duration, single save, discard and recording error")
    }

    @MainActor private static func verifyAutomaticTranscription(root: URL) async throws {
        let audio = root.appendingPathComponent("speech.aiff")
        try makeAudio(audio)
        let vault = root.appendingPathComponent("transcription-vault", isDirectory: true)
        let saved = try await VaultRPC.call("save_voice", ["title":"Synthetic voice", "kind":"audio", "file":audio.path], vault: vault)
        let value = try JSONSerialization.jsonObject(with: saved) as! [String: Any]
        precondition(value["kind"] as? String == "voiceNote")
        let id = value["id"] as! String
        let version = value["version"] as! Int
        let managed = URL(fileURLWithPath: value["file"] as! String)
        let runner = VoiceTranscription()
        var calls = 0
        let transcribe: (URL) async throws -> String = { url in
            calls += 1
            precondition(url == managed && (try? Data(contentsOf: url).isEmpty) == false)
            return "Synthetic transcript"
        }
        let save: (String, URL, Int, String) async throws -> Void = { id, vault, version, text in
            _ = try await VaultRPC.call("agent_update", ["id":id,"if_version":version,"body":text], vault:vault)
        }
        try await runner.run(id:id, vault:vault, audio:managed, version:version, transcribe:transcribe, save:save)
        try await runner.run(id:id, vault:vault, audio:managed, version:version, transcribe:transcribe, save:save)
        precondition(calls == 1)
        let after = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("read", ["id":id], vault:vault))
        let model = LibraryModel(vault: vault)
        let replace = VoiceTranscriptDraft(text: "Revised transcript", original: after.body, id: id,
                                           path: managed.path, vault: vault, library: model.spaceDragLibrary)
        let audioBefore = try Data(contentsOf: managed)
        let draftResult = try await replace.save(to: model)
        precondition(draftResult == "Revised transcript")
        let changed = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("read", ["id": id], vault: vault))
        precondition(changed.body == draftResult && changed.file == managed.path)
        precondition((try? Data(contentsOf: managed)) == audioBefore)
        do {
            _ = try await replace.save(to: model)
            preconditionFailure("A stale proposed transcript must not overwrite the current transcript")
        } catch {}
        let sound = try await VaultRPC.call("save", ["title": "Audio file", "kind": "audio", "body": "Existing note", "file": audio.path], vault: vault)
        let standalone = try JSONDecoder().decode(Capture.self, from: sound)
        let append = VoiceTranscriptDraft(text: "Transcribed audio", original: standalone.body, id: standalone.id,
                                          path: standalone.file!, vault: vault, library: model.spaceDragLibrary)
        let appended = try await append.save(to: model)
        precondition(appended == "Existing note\n\nTranscribed audio")
        let latest = try await VoiceTranscriptDraft.readRecording(id: standalone.id, path: standalone.file!, vault: vault)
        let appendAgain = VoiceTranscriptDraft(text: "More speech", original: latest.body, id: latest.id,
                                               path: latest.file!, vault: vault, library: model.spaceDragLibrary)
        let appendedAgain = try await appendAgain.save(to: model)
        precondition(appendedAgain == appended + "\n\nMore speech")
        _ = try await VaultRPC.call("update", ["id": id, "trashed": true], vault: vault)
        do {
            _ = try await VoiceTranscriptDraft.readRecording(id: id, path: managed.path, vault: vault)
            preconditionFailure("A trashed recording must be rejected before transcription")
        } catch {}
        print("Manual transcripts: replaced Voice Note, rejected stale draft, preserved audio, and appended standalone Audio")
        precondition(after.kind == "voiceNote" && after.body == "Synthetic transcript" && after.file == managed.path)

        let second = try await VaultRPC.call("save_voice", ["title":"Edited voice", "kind":"audio", "file":audio.path], vault:vault)
        let original = try JSONSerialization.jsonObject(with: second) as! [String:Any]
        let otherID = original["id"] as! String
        _ = try await VaultRPC.call("update", ["id":otherID,"body":"User edit"], vault:vault)
        do {
            try await runner.run(id:otherID, vault:vault, audio:managed, version:original["version"] as! Int, transcribe:transcribe, save:save)
            preconditionFailure("A stale transcript must not replace the edit")
        } catch {}
        let edited = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("read", ["id":otherID], vault:vault))
        precondition(edited.body == "User edit" && edited.file != nil)
        let third = try await VaultRPC.call("save_voice", ["title":"Denied voice", "kind":"audio", "file":audio.path], vault:vault)
        let denied = try JSONSerialization.jsonObject(with: third) as! [String:Any]
        let deniedID = denied["id"] as! String
        do {
            try await runner.run(id:deniedID, vault:vault, audio:managed, version:denied["version"] as! Int,
                transcribe:{ _ in throw LibraryFailure("Speech Recognition permission is off.") }, save:save)
            preconditionFailure("Denied transcription should fail")
        } catch {}
        let retained = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("read", ["id":deniedID], vault:vault))
        precondition(retained.body.isEmpty && retained.file != nil)
        print("Automatic transcription: one submission, preserved audio and stale-edit protection passed")
    }

    @MainActor private static func verifyPermissionLifecycle(root: URL) async throws {
        let url = root.appendingPathComponent("permission-test.m4a")
        var access: VoiceCaptureSession.Access = .denied
        var creations = 0
        var imports = 0
        let recorder = SyntheticRecorder()
        let session = VoiceCaptureSession(url: url, authorize: { access }, makeRecorder: {
            creations += 1
            return recorder
        }) { _ in imports += 1 }
        await session.prepare()
        precondition(session.phase == .denied && creations == 0)
        await session.prepare()
        precondition(session.phase == .denied && creations == 0)
        access = .restricted
        await session.prepare()
        precondition(session.phase == .restricted && creations == 0)
        access = .allowed
        await session.prepare()
        precondition(session.phase == .recording && creations == 1 && recorder.recordings == 1)
        session.discard()
        await session.prepare()
        precondition(session.phase == .closed && recorder.stops == 1 && creations == 1 && imports == 0)
        precondition(!FileManager.default.fileExists(atPath: url.path))

        var continuation: CheckedContinuation<VoiceCaptureSession.Access, Never>?
        let canceled = VoiceCaptureSession(url: url, authorize: {
            await withCheckedContinuation { continuation = $0 }
        }, makeRecorder: { creations += 1; return SyntheticRecorder() }) { _ in imports += 1 }
        let pending = Task { await canceled.prepare() }
        await Task.yield()
        precondition(continuation != nil)
        canceled.discard()
        continuation?.resume(returning: .allowed)
        await pending.value
        precondition(canceled.phase == .closed && creations == 1 && imports == 0)
        precondition(!FileManager.default.fileExists(atPath: url.path))
        var pendingRequests: [CheckedContinuation<VoiceCaptureSession.Access, Never>] = []
        let overlap = VoiceCaptureSession(url: url, authorize: {
            await withCheckedContinuation { pendingRequests.append($0) }
        }, makeRecorder: { creations += 1; return SyntheticRecorder() }) { _ in imports += 1 }
        let first = Task { await overlap.prepare() }
        await Task.yield()
        let second = Task { await overlap.prepare() }
        await Task.yield()
        precondition(pendingRequests.count == 2)
        pendingRequests[0].resume(returning: .allowed)
        await first.value
        precondition(overlap.phase == .preparing && creations == 1)
        pendingRequests[1].resume(returning: .denied)
        await second.value
        precondition(overlap.phase == .denied && creations == 1)
        overlap.discard()
        print("Voice permissions: denial, restriction, retry, approval and canceled pending request passed")
    }

    @MainActor private static func verifyImportRetry(root: URL) async throws {
        let model = LibraryModel()
        let target = model.vault
        let other = root.appendingPathComponent("Other Vault", isDirectory: true)
        let space = "Recording Destination"
        precondition(target.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL)
        let audio = root.appendingPathComponent("retry.aiff")
        try makeAudio(audio)
        let original = try Data(contentsOf: audio)

        // A file at the intended vault path forces a genuine helper failure.
        try Data().write(to: target)
        model.space = space
        let recording = VoiceCaptureSession(url: audio, model: model)
        let recorder = SyntheticRecorder()
        recording.start(recorder)
        recorder.currentTime = 1
        try model.switchVault(other)
        model.space = "Wrong Destination"
        recording.save()
        recording.finish(successfully: true)
        try await wait { recording.phase == .saveFailed }
        let retained = try Data(contentsOf: audio)
        precondition(retained == original && recording.failure != nil)

        try FileManager.default.removeItem(at: target)
        recording.retrySave()
        try await wait { recording.phase == .closed }
        precondition(!FileManager.default.fileExists(atPath: audio.path))
        let data = try await VaultRPC.call("list", [:], vault: target)
        let captures = try JSONDecoder().decode([Capture].self, from: data)
        precondition(captures.count == 1 && captures[0].spaces == [space])
        let imported = try Data(contentsOf: URL(fileURLWithPath: captures[0].file!))
        precondition(imported == original)
        precondition(captures[0].kind == "voiceNote")
        let reopened = try AVAudioFile(forReading: URL(fileURLWithPath: captures[0].file!))
        precondition(reopened.length == 800 && reopened.processingFormat.sampleRate == 8_000)
        let empty = try await VaultRPC.call("count", [:], vault: other)
        precondition(String(decoding: empty, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "0")
        print("Failed RPC retained audio; retry stored exact bytes in the original vault and Space")
    }

    @MainActor private static func wait(_ predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !predicate() {
            guard ContinuousClock.now < deadline else { throw LibraryFailure("Timed out waiting for voice import") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private static func makeAudio(_ url: URL) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 800)!
        buffer.frameLength = 800
        for index in 0..<800 {
            buffer.floatChannelData![0][index] = Float(sin(Double(index) * 0.1)) * 0.08
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }
}

@MainActor
private final class SyntheticRecorder: VoiceRecorder {
    var currentTime: TimeInterval = 0
    var recordings = 0
    var pauses = 0
    var stops = 0
    func record() -> Bool { recordings += 1; return true }
    func pause() { pauses += 1 }
    func stop() { stops += 1 }
}
