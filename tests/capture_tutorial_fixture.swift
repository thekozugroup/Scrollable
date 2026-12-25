import AppKit
import SwiftUI
import Vision

@main
enum CaptureTutorialFixture {
    @MainActor static func main() async throws {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        precondition(Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil)
        let icons = DockIcon.allCases.compactMap { $0.image.tiffRepresentation }
        precondition(Set(icons).count == DockIcon.allCases.count)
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
        let host = NSHostingView(rootView: WelcomeView(model: model, screenAccess: access) {}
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
        let welcome = try recognizedText(in: host, output: CommandLine.arguments.dropFirst(2).first)
        precondition(welcome.contains("Get started") && welcome.contains("Setup takes about a minute"), welcome)
        precondition(!panel.isVisible && !panel.isKeyWindow)
        precondition(preflights == 0 && announcements.isEmpty)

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
        let finish = try recognizedText(in: host, output: CommandLine.arguments.dropFirst(3).first)
        precondition(finish.contains("Change folder") && finish.contains("Open library"), finish)
        let lastPreflight = preflights
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        precondition(preflights == lastPreflight)
        print("Screen access follows simulated grants and revocations, announces changes once, and stays optional.")

        precondition(panel.childWindows?.isEmpty ?? true)
        precondition(!panel.isKeyWindow && !panel.isVisible)
        print("Welcome and screen access lead directly to one library folder confirmation.")
    }
}
