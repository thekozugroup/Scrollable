import AppKit
import AVFoundation
import Carbon
import SwiftUI

private func showScrollable(_ notification: String? = nil) {
    NSApp.activate(ignoringOtherApps: true)
    if let window = NSApp.windows.first(where: { $0.canBecomeKey && !($0 is NSPanel) }) {
        window.makeKeyAndOrderFront(nil)
    }
    if let notification {
        NotificationCenter.default.post(name: Notification.Name(notification), object: nil)
    }
}

struct QuickCaptureMenu: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Capture") { openLibrary("ScrollableNewCapture") }
        Divider()
        Button("Screenshot") { screenshot() }
        Button("Note") { note() }
        Button("Link") { link() }
        Button("Media") { media() }
        Button("Voice") { Self.recordVoice(model: model) }
        Button("Color") { color() }
        Divider()
        Button("Open App") { openLibrary() }
        Button("Search") { openLibrary("ScrollableSearch") }
        Divider()
        Button("Quit Scrollable") { NSApp.terminate(nil) }
    }

    private func openLibrary(_ notification: String? = nil) {
        openWindow(id: "library")
        NSApp.activate(ignoringOtherApps: true)
        if let notification {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Notification.Name(notification), object: nil)
            }
        }
    }

    private func input(_ title: String, placeholder: String) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = placeholder
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private func note() {
        guard let text = input("New Note", placeholder: "Note text") else { return }
        var fields: [String: Any] = ["title": text, "body": text]
        if let space = model.space { fields["space"] = space }
        model.save(fields)
    }

    private func link() {
        guard let text = input("Save Link", placeholder: "https://example.com"),
              let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), url.host != nil else { return }
        model.save(["title": text, "url": text])
    }

    private func media() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "Import"
        if panel.runModal() == .OK, !panel.urls.isEmpty { model.importFiles(panel.urls) }
    }

    private func screenshot() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("scrollable-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", url.path]
        process.terminationHandler = { process in
            Task { @MainActor in
                guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: url.path) else {
                    try? FileManager.default.removeItem(at: url)
                    return
                }
                await model.importTemporary(url)
            }
        }
        do { try process.run() } catch { model.error = error.localizedDescription }
    }

    static func recordVoice(model: LibraryModel) {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            Task { @MainActor in
                guard granted else { model.error = "Microphone access is required to record voice."; return }
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("scrollable-\(UUID().uuidString).m4a")
                do {
                    let recorder = try AVAudioRecorder(url: url, settings: [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
                    ])
                    guard recorder.record() else { throw LibraryFailure("Could not start recording.") }
                    NSApp.activate(ignoringOtherApps: true)
                    let alert = NSAlert()
                    alert.messageText = "Recording voice"
                    alert.informativeText = "Choose Save to finish recording."
                    alert.addButton(withTitle: "Save")
                    alert.addButton(withTitle: "Cancel")
                    let response = alert.runModal()
                    let duration = recorder.currentTime
                    recorder.stop()
                    guard response == .alertFirstButtonReturn, duration > 0 else {
                        try? FileManager.default.removeItem(at: url)
                        return
                    }
                    await model.importTemporary(url)
                } catch {
                    try? FileManager.default.removeItem(at: url)
                    model.error = error.localizedDescription
                }
            }
        }
    }

    private func color() {
        NSColorSampler().show { color in
            guard let rgb = color?.usingColorSpace(.sRGB) else { return }
            let hex = String(format: "#%02X%02X%02X", Int((rgb.redComponent * 255).rounded()), Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
            Task { @MainActor in model.save(["title": hex, "body": hex, "kind": "color"]) }
        }
    }
}

@MainActor
final class CaptureShortcuts {
    private var handler: EventHandlerRef?
    private var capture: EventHotKeyRef?
    private var search: EventHotKeyRef?

    init(model: LibraryModel) {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == OSType(0x5343524C) else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async {
                showScrollable(id.id == 1 ? "ScrollableNewCapture" : "ScrollableSearch")
            }
            return noErr
        }
        let status = InstallEventHandler(GetApplicationEventTarget(), callback, 1, &type, nil, &handler)
        guard status == noErr else { model.error = "Could not install global shortcuts (\(status))."; return }
        let modifiers = UInt32(cmdKey | shiftKey)
        let first = RegisterEventHotKey(UInt32(kVK_ANSI_C), modifiers, EventHotKeyID(signature: 0x5343524C, id: 1), GetApplicationEventTarget(), 0, &capture)
        let second = RegisterEventHotKey(UInt32(kVK_ANSI_F), modifiers, EventHotKeyID(signature: 0x5343524C, id: 2), GetApplicationEventTarget(), 0, &search)
        if first != noErr || second != noErr { model.error = "A global shortcut could not be registered; it may already be in use." }
    }

    deinit {
        if let capture { UnregisterEventHotKey(capture) }
        if let search { UnregisterEventHotKey(search) }
        if let handler { RemoveEventHandler(handler) }
    }
}
