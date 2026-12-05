import AppKit
import SwiftUI
import Vision

@main
enum CaptureTutorialFixture {
    @MainActor static func main() async throws {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let lessons = WelcomeView.CaptureLesson.allCases
        precondition(lessons.map(\.rawValue) == ["Shortcut", "Copy and keep", "Note", "Link", "Screenshot", "Voice", "Color"])
        for (index, lesson) in lessons.enumerated() {
            precondition(lesson.accessibilityPageLabel == "\(lesson.rawValue), page \(index + 1) of 7")
            precondition(lesson.adjacent.previous == (index == 0 ? nil : lessons[index - 1]))
            precondition(lesson.adjacent.next == (index == lessons.count - 1 ? nil : lessons[index + 1]))
        }
        let model = LibraryModel()
        let bounds = CGRect(x: 0, y: 0, width: 820, height: 580)
        var granted = false
        var preflights = 0
        var announcements: [String] = []
        let access = WelcomeView.ScreenAccess(preflight: {
            preflights += 1
            return granted
        }, request: {
            preconditionFailure("Entering the permission page should only preflight")
        }, announce: { announcements.append($0) })
        let host = NSHostingView(rootView: WelcomeView(model: model, startAtCapture: true, screenAccess: access) {}
            .environment(\.colorScheme, .light))
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.contentView = host
        defer { panel.contentView = nil }
        host.frame = bounds
        func recognizedText() async throws -> String {
            host.layoutSubtreeIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
            host.cacheDisplay(in: bounds, to: bitmap)
            let png = bitmap.representation(using: .png, properties: [:])!
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(data: png).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " | ")
        }
        let text = try await recognizedText()
        precondition(text.localizedCaseInsensitiveContains("Shortcut"), text)
        precondition(text.localizedCaseInsensitiveContains("Try it"), text)
        precondition(text.localizedCaseInsensitiveContains("Capture from anywhere"), text)
        precondition(!text.localizedCaseInsensitiveContains("Shortcut received"), text)
        NotificationCenter.default.post(name: .init("ScrollableGlobalCapture"), object: nil)
        try await Task.sleep(for: .milliseconds(40))
        let acknowledged = try await recognizedText()
        precondition(acknowledged.localizedCaseInsensitiveContains("Shortcut received"), acknowledged)
        precondition(!panel.isVisible && !panel.isKeyWindow)

        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                   windowNumber: panel.windowNumber, context: nil, characters: "\r",
                                   charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        precondition(host.performKeyEquivalent(with: key), "Return should enter the permission page")
        try await Task.sleep(for: .milliseconds(40))
        let denied = try await recognizedText()
        precondition(denied.contains("Set up screen capture") && denied.contains("Continue without access"), denied)
        precondition(preflights == 1 && announcements.isEmpty)

        granted = true
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(40))
        let allowed = try await recognizedText()
        precondition(allowed.contains("Screen capture is on") && allowed.contains("ready to save screenshots"), allowed)
        precondition(!allowed.contains("Request screen access") && !allowed.contains("Continue without access"), allowed)
        precondition(announcements == ["Screen recording allowed"])
        if CommandLine.arguments.count == 2 {
            let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
            host.cacheDisplay(in: bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(30))
        precondition(announcements == ["Screen recording allowed"])
        granted = false
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(40))
        let revoked = try await recognizedText()
        precondition(revoked.contains("Continue without access"), revoked)
        precondition(announcements == ["Screen recording allowed", "Screen recording access is off"])
        precondition(host.performKeyEquivalent(with: key), "Return should continue without permission")
        try await Task.sleep(for: .milliseconds(40))
        let ai = try await recognizedText()
        precondition(ai.contains("Connect AI"), ai)
        let lastPreflight = preflights
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        precondition(preflights == lastPreflight)
        print("Screen access follows simulated grants and revocations, announces changes once, and stays optional.")

        let anchor = OnboardingLibraryBackdrop.Anchor()
        host.addSubview(anchor)
        precondition(anchor.backdrop == nil)
        anchor.model = model
        anchor.updateBackdrop()
        guard let library = anchor.backdrop else { preconditionFailure("The tutorial should open a Library backdrop") }
        precondition(library.parent === panel && panel.childWindows?.count == 1)
        precondition(!library.canBecomeKey && library.ignoresMouseEvents)
        precondition(library.frame.width >= panel.frame.width && library.frame.height >= panel.frame.height)
        anchor.updateBackdrop()
        precondition(anchor.backdrop === library && panel.childWindows?.count == 1)
        OnboardingLibraryBackdrop.dismantleNSView(anchor, coordinator: ())
        precondition(anchor.backdrop == nil && library.parent == nil)
        precondition(!library.isVisible && (panel.childWindows?.isEmpty ?? true))
        print("Seven capture lessons have consistent navigation and page labels. The tutorial renders its shortcut acknowledgment and manages one Library backdrop.")
    }
}
