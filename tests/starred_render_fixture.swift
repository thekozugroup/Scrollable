import AppKit
import SwiftUI
import Vision

@main
enum StarredRenderFixture {
    @MainActor
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count >= 2, ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] != nil else {
            fatalError("Pass output PNG and set SCROLLABLE_VAULT to a disposable path")
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let suite = "org.thekozugroup.Scrollable.QA.Starred.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = LibraryModel()
        model.scope = "favorites"
        let bounds = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let host = NSHostingView(rootView: LibraryView(model: model, inspectorVisible: false)
            .environmentObject(model)
            .defaultAppStorage(defaults)
            .environment(\.colorScheme, .light)
            .environment(\.displayScale, 2))
        host.frame = bounds
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        panel.appearance = NSAppearance(named: .aqua)
        panel.contentView = host
        for _ in 0..<5 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            host.layoutSubtreeIfNeeded()
        }
        precondition(host.bounds.size == bounds.size && !panel.isVisible)
        let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
        host.cacheDisplay(in: bounds, to: bitmap)
        let png = bitmap.representation(using: .png, properties: [:])!
        let candidate = try measure(png, label: "candidate")
        precondition(candidate.contains { $0.contains("No starred captures") })
        precondition(candidate.contains { $0.contains("Star a capture") })
        try png.write(to: URL(fileURLWithPath: args[1]), options: .atomic)
        for reference in args.dropFirst(2) {
            _ = try measure(Data(contentsOf: URL(fileURLWithPath: reference)), label: "comparison")
        }
        panel.contentView = nil
    }

    private static func measure(_ data: Data, label: String) throws -> [String] {
        let bitmap = NSBitmapImageRep(data: data)!
        let scale = CGFloat(bitmap.pixelsWide) / (bitmap.pixelsWide == 3456 ? 1728 : 1280)
        let height = CGFloat(bitmap.pixelsHigh) / scale
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(data: data).perform([request])
        print("\(label) bitmap \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
        let labels = (request.results ?? []).compactMap { result -> String? in
            guard let text = result.topCandidates(1).first?.string else { return nil }
            let rect = result.boundingBox
            if rect.minX > 0.25 || text == "Starred" {
                print(String(format: "  x=%.1f y=%.1f w=%.1f h=%.1f %@",
                             rect.minX * CGFloat(bitmap.pixelsWide) / scale, (1 - rect.maxY) * height,
                             rect.width * CGFloat(bitmap.pixelsWide) / scale, rect.height * height, text))
            }
            return text
        }
        return labels
    }
}
