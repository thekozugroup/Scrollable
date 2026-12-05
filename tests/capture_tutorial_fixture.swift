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
        let host = NSHostingView(rootView: WelcomeView(model: model, startAtCapture: true, openCapture: {}) {}.environment(\.colorScheme, .light))
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.contentView = host
        defer { panel.contentView = nil }
        host.frame = bounds
        func recognizedText() async throws -> String {
            host.layoutSubtreeIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
            host.cacheDisplay(in: bounds, to: bitmap)
            let png = bitmap.representation(using: .png, properties: [:])!
            return try await Task.detached {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                try VNImageRequestHandler(data: png).perform([request])
                return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " | ")
            }.value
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
