import AppKit
import SwiftUI
import Vision

@main
enum CaptureTutorialFixture {
    @MainActor static func main() throws {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let model = LibraryModel()
        let bounds = CGRect(x: 0, y: 0, width: 820, height: 580)
        let host = NSHostingView(rootView: WelcomeView(model: model, startAtCapture: true, openCapture: {}) {}.environment(\.colorScheme, .light))
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.contentView = host
        host.frame = bounds
        host.layoutSubtreeIfNeeded()
        let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
        host.cacheDisplay(in: bounds, to: bitmap)
        let png = bitmap.representation(using: .png, properties: [:])!
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(data: png).perform([request])
        let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " | ")
        precondition(text.localizedCaseInsensitiveContains("Shortcut"), text)
        precondition(text.localizedCaseInsensitiveContains("Try it"), text)
        precondition(text.localizedCaseInsensitiveContains("Capture from anywhere"), text)
        precondition(!panel.isVisible && !panel.isKeyWindow)
        print("Capture tutorial rendered without a foreground window: \(text)")
        panel.contentView = nil
    }
}
