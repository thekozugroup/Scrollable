import AppKit
import SwiftUI
import Vision

@main
enum CaptureTutorialFixture {
    @MainActor static func main() async throws {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let lessons = WelcomeView.CaptureLesson.allCases
        precondition(lessons.map(\.rawValue) == ["Shortcut", "Copy and keep", "Drag and drop", "Safari", "Chrome", "iPhone and iPad"])
        for (index, lesson) in lessons.enumerated() {
            precondition(lesson.accessibilityPageLabel == "\(lesson.rawValue), page \(index + 1) of 6")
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
        func recognizedText(in view: NSView, output: String? = nil) throws -> String {
            view.layoutSubtreeIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: bounds)!
            view.cacheDisplay(in: bounds, to: bitmap)
            let png = bitmap.representation(using: .png, properties: [:])!
            if let output { try png.write(to: URL(fileURLWithPath: output)) }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(data: png).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " | ")
        }
        if let output = CommandLine.arguments.dropFirst(3).first {
            let welcome = NSHostingView(rootView: WelcomeView(model: model) {}
                .environment(\.colorScheme, .light))
            panel.contentView = welcome
            welcome.frame = bounds
            let welcomeText = try recognizedText(in: welcome, output: output)
            precondition(welcomeText.contains("Get started") && welcomeText.contains("Setup takes about a minute"), welcomeText)
            panel.contentView = host
        }
        let text = try recognizedText(in: host, output: CommandLine.arguments.dropFirst(2).first)
        precondition(text.localizedCaseInsensitiveContains("Shortcut"), text)
        precondition(text.localizedCaseInsensitiveContains("Try it"), text)
        precondition(text.localizedCaseInsensitiveContains("Capture from anywhere"), text)
        precondition(!text.localizedCaseInsensitiveContains("Shortcut received"), text)
        NotificationCenter.default.post(name: .init("ScrollableGlobalCapture"), object: nil)
        try await Task.sleep(for: .milliseconds(40))
        let acknowledged = try recognizedText(in: host)
        precondition(acknowledged.localizedCaseInsensitiveContains("Shortcut received"), acknowledged)
        precondition(!panel.isVisible && !panel.isKeyWindow)

        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                   windowNumber: panel.windowNumber, context: nil, characters: "\r",
                                   charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        precondition(host.performKeyEquivalent(with: key), "Return should enter the permission page")
        try await Task.sleep(for: .milliseconds(40))
        let denied = try recognizedText(in: host)
        precondition(denied.contains("Set up screen capture") && denied.contains("Continue without access"), denied)
        precondition(preflights == 1 && announcements.isEmpty)

        granted = true
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(40))
        let allowed = try recognizedText(in: host, output: CommandLine.arguments.dropFirst().first)
        precondition(allowed.contains("Screen capture is on") && allowed.contains("save screenshots") && allowed.contains("Turned on"), allowed)
        precondition(!allowed.contains("Request screen access") && !allowed.contains("Continue without access"), allowed)
        precondition(announcements == ["Screen recording allowed"])
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(30))
        precondition(announcements == ["Screen recording allowed"])
        granted = false
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(40))
        let revoked = try recognizedText(in: host)
        precondition(revoked.contains("Continue without access"), revoked)
        precondition(announcements == ["Screen recording allowed", "Screen recording access is off"])
        precondition(host.performKeyEquivalent(with: key), "Return should continue without permission")
        try await Task.sleep(for: .milliseconds(40))
        let ai = try recognizedText(in: host, output: CommandLine.arguments.dropFirst(4).first)
            .replacingOccurrences(of: "Al", with: "AI")
        for label in ["Connect AI", "OpenAI", "Claude", "Gemini", "OpenRouter", "Ollama", "Continue without AI"] {
            precondition(ai.contains(label), ai)
        }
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
        print("Six capture lessons have consistent navigation and page labels. The tutorial renders its shortcut acknowledgment and manages one Library backdrop.")
    }
}
