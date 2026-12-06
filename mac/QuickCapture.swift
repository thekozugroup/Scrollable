import AppKit
import Carbon
import SwiftUI

struct QuickCaptureMenu: View {
    @ObservedObject var model: LibraryModel
    let openQuickSearch: () -> Void
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Capture") { openLibrary("ScrollableNewCapture") }
        Divider()
        Button("Screenshot") { Self.screenshot(model: model) }
        Button("Note") { note() }
        Button("Link") { link() }
        Button("Media") { media() }
        Button("Voice") { Self.recordVoice(model: model) }
        Button("Color") { color() }
        Divider()
        Button("Open App") { openLibrary() }
        Button("Search", action: openQuickSearch)
        Button("Settings…") { model.openSettings?() }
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
        model.reviewMediaCapture()
    }

    static func screenshot(model: LibraryModel) {
        let source = ScreenshotSource.frontmost()
        let target = model.vault
        let destination = model.space
        ScreenshotPermission.run {
            MediaCaptureReview.captureScreenshot { result in
                switch result {
                case .success(let file?):
                    NSApp.activate(ignoringOtherApps: true)
                    model.reviewMediaCapture(screenshot: file, source: source, vault: target, space: destination)
                case .success(nil): break
                case .failure(let error): model.error = error.localizedDescription
                }
            }
        }
    }

    static func recordVoice(model: LibraryModel) {
        VoiceCaptureWindow.open(model: model)
    }

    private func color() { Self.color(model: model) }

    static func color(model: LibraryModel) {
        let target = model.vault, library = model.spaceDragLibrary
        NSColorSampler().show { color in
            guard let color, let hex = CaptureSwatch.hex(for: color) else { return }
            Task { @MainActor in await model.saveSampledColor(hex, in: target, library: library) }
        }
    }
}

@MainActor
final class CaptureShortcuts {
    private struct Registration {
        let reference: EventHotKeyRef
        let id: UInt32
        let binding: ShortcutBinding
    }

    static let recorded = Notification.Name("ScrollableRecordedGlobalShortcut")
    private var handler: EventHandlerRef?
    private var handlerStatus: OSStatus = noErr
    private var registrations: [ShortcutAction: Registration] = [:]
    private var nextID: UInt32 = 0
    private var isRecording = false
    private var eventGeneration: UInt64 = 0
    private let openQuickSearch: () -> Void
    private let openCapture: () -> Void
    private let choose: (GlobalCaptureAction) -> Void
    private let model: LibraryModel

    init(model: LibraryModel, openCapture: @escaping () -> Void, openQuickSearch: @escaping () -> Void,
         choose: @escaping (GlobalCaptureAction) -> Void) {
        self.openCapture = openCapture
        self.openQuickSearch = openQuickSearch
        self.choose = choose
        self.model = model
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == 0x5343524C else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<CaptureShortcuts>.fromOpaque(context).takeUnretainedValue()
            let pressed = id.id
            MainActor.assumeIsolated { owner.enqueue(pressed) }
            return noErr
        }
        handlerStatus = InstallEventHandler(GetApplicationEventTarget(), callback, 1, &type,
                                            Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func load(_ bindings: [ShortcutAction: ShortcutBinding]) -> [ShortcutAction: String] {
        var failures: [ShortcutAction: String] = [:]
        for action in ShortcutAction.globals {
            if let error = apply(bindings[action], for: action) { failures[action] = error }
        }
        return failures
    }

    func apply(_ binding: ShortcutBinding?, for action: ShortcutAction) -> String? {
        let previous = registrations[action]
        if let binding, let previous,
           (previous.binding.keyCode, previous.binding.modifiers) == (binding.keyCode, binding.modifiers) {
            registrations[action] = Registration(reference: previous.reference, id: previous.id, binding: binding)
            return nil
        }
        var next: Registration?
        if let binding {
            guard handlerStatus == noErr else { return "Could not install global shortcuts (\(handlerStatus))." }
            nextID &+= 1
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(binding.keyCode, binding.modifiers, EventHotKeyID(signature: 0x5343524C, id: nextID),
                                             GetApplicationEventTarget(), 0, &reference)
            guard status == noErr, let reference else {
                return "Shortcut unavailable (\(status)). Choose another."
            }
            next = Registration(reference: reference, id: nextID, binding: binding)
        }
        if let previous {
            let status = UnregisterEventHotKey(previous.reference)
            guard status == noErr else {
                if let next { UnregisterEventHotKey(next.reference) }
                return "Could not replace the shortcut (\(status))."
            }
        }
        registrations[action] = next
        return nil
    }

    func beginRecording() {
        eventGeneration &+= 1
        isRecording = true
    }

    func endRecording() {
        eventGeneration &+= 1
        isRecording = false
    }

    private func enqueue(_ id: UInt32) {
        guard let (action, registration) = registrations.first(where: { $0.value.id == id }) else { return }
        let generation = eventGeneration
        DispatchQueue.main.async { [weak self] in
            guard let self, self.eventGeneration == generation, self.registrations[action]?.id == id else { return }
            if self.isRecording, NSApp.isActive, NSApp.keyWindow != nil {
                NotificationCenter.default.post(name: Self.recorded, object: registration.binding)
            } else {
                self.perform(action)
            }
        }
    }

    private func perform(_ action: ShortcutAction) {
        switch action {
        case .quickCapture:
            NotificationCenter.default.post(name: .init("ScrollableGlobalCapture"), object: nil)
            openCapture()
        case .spotlightSearch: openQuickSearch()
        case .quickScreenshot: QuickCaptureMenu.screenshot(model: model)
        case .quickNote: choose(.note)
        case .quickLink: choose(.link)
        case .quickMedia: choose(.media)
        case .quickVoice: choose(.voice)
        default: break
        }
    }

    deinit {
        for registration in registrations.values { UnregisterEventHotKey(registration.reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}
