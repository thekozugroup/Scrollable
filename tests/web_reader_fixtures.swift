import AppKit
import Foundation
import SwiftUI
import WebKit

@main
struct WebReaderFixtures {
    @MainActor static func main() async throws {
        let mode = CommandLine.arguments[1]
        let source = URL(string: CommandLine.arguments[2])!
        let helper = CommandLine.arguments[3]
        let vault = CommandLine.arguments[4]
        if mode == "offline" {
            do {
                _ = try await ContentExtraction.fields(forLink: source)
                preconditionFailure("fixture must be offline")
            } catch {}
            let published = try rpc("list", ["query": "survives"], helper: helper, vault: vault) as! [[String: Any]]
            precondition(published.count == 1)
            let record = try rpc("read", ["id": published[0]["id"]!], helper: helper, vault: vault) as! [String: Any]
            verify(record, source: source)
            print("Fresh-process offline lookup and source identity passed")
            return
        }

        let final = source.deletingLastPathComponent().appendingPathComponent("article")
        let article = try await ContentExtraction.webArticle(from: source)
        precondition(article.sourceURL == source && article.finalURL == final)
        let coverURL = source.deletingLastPathComponent().appendingPathComponent("cover.png")
        precondition(article.imageURL == coverURL && article.automaticImageURL == coverURL)
        let cover = try await ContentExtraction.webImage(from: coverURL)
        let raster = InlineNoteImage.raster(cover)
        precondition(raster?.width == 24 && raster?.height == 16)
        let external = try await ContentExtraction.webArticle(from: source.deletingLastPathComponent().appendingPathComponent("external-image"))
        precondition(external.automaticImageURL == nil && external.imageURL?.host() == "localhost")
        let externalImage = try await ContentExtraction.webImage(from: external.imageURL!)
        precondition(InlineNoteImage.raster(externalImage)?.width == 24)
        let unsafe = try await ContentExtraction.webArticle(from: source.deletingLastPathComponent().appendingPathComponent("unsafe-image"))
        precondition(unsafe.imageURL == nil)
        let saved = try rpc("save", try await ContentExtraction.fields(forLink: source), helper: helper, vault: vault) as! [String: Any]
        verify(saved, source: source)
        for path in ["file", "other-origin", "credentials", "download", "loop"] {
            do {
                _ = try await ContentExtraction.fields(forLink: source.deletingLastPathComponent().appendingPathComponent(path))
                preconditionFailure("accepted \(path)")
            } catch {}
        }
        let host = URL(string: "https://example.com/start")!
        let elsewhere = URL(string: "https://example.org/")!
        precondition(LiveWebSurface.decision(source: host, target: elsewhere, mainFrame: true,
                                            clicked: true, download: false) == .offerBrowser)
        precondition(LiveWebSurface.decision(source: host, target: elsewhere, mainFrame: false,
                                            clicked: false, download: false) == .block)
        precondition(LiveWebSurface.decision(source: host, target: URL(fileURLWithPath: "/etc/hosts"),
                                            mainFrame: true, clicked: true, download: false) == .block)
        precondition(!ContentExtraction.allowsWebNavigation(from: host, to: URL(string: "http://example.com/")!))

        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        var loaded: URL?
        var failed: String?
        let coordinator = LiveWebSurface.Coordinator(
            source: source, pendingLink: .constant(nil),
            failure: Binding(get: { failed }, set: { failed = $0 }),
            finalURL: Binding(get: { loaded }, set: { loaded = $0 })
        )
        let view = LiveWebSurface.makeWebView(source: source, coordinator: coordinator)
        defer { LiveWebSurface.dismantleNSView(view, coordinator: coordinator) }
        for _ in 0..<100 where loaded == nil && failed == nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        precondition(loaded == final, failed ?? "WebKit did not finish")
        precondition(!view.configuration.websiteDataStore.isPersistent)
        let title = try await view.evaluateJavaScript("document.title") as? String
        precondition(title == "Redirected fixture")
        let ranScript = try await view.evaluateJavaScript("document.body.dataset.live || 'blocked'") as? String
        precondition(ranScript == "blocked")
        let screenshot = try await LiveWebSurface.screenshot(of: source)
        let screenshotRaster = InlineNoteImage.raster(screenshot)
        precondition(screenshotRaster.map { $0.width >= 1000 && $0.height >= 625 } == true)
        let sample = NSBitmapImageRep(cgImage: screenshotRaster!).colorAt(x: 900, y: 500)?.usingColorSpace(.deviceRGB)
        precondition(sample.map { $0.greenComponent > $0.redComponent + 0.2 && $0.greenComponent > $0.blueComponent + 0.15 } == true)
        let imagePath = URL(fileURLWithPath: vault).appendingPathComponent("test-cover.png")
        try cover.write(to: imagePath)
        defer { try? FileManager.default.removeItem(at: imagePath) }
        let result = try rpc("set_link_cover", ["id": saved["id"]!, "source_url": source.absoluteString,
                                               "mode": "page", "images": ["page": imagePath.path]],
                             helper: helper, vault: vault)
        let captured = try JSONDecoder().decode(Capture.self, from: JSONSerialization.data(withJSONObject: result))
        precondition(captured.file == nil)
        precondition(captured.link_cover == "page")
        precondition(LinkCoverSource.image(in: captured, preferred: .screenshot)?.hasSuffix(".png") == true)
        let overlaid = try rpc("set_link_cover", ["id": saved["id"]!, "source_url": source.absoluteString,
                                                 "images": ["custom": imagePath.path]], helper: helper, vault: vault)
        let custom = try JSONDecoder().decode(Capture.self, from: JSONSerialization.data(withJSONObject: overlaid))
        precondition(custom.link_cover == "page")
        precondition(LinkCoverSource.image(in: custom, preferred: .page) == LinkCoverSource.custom.image(in: custom))
        let reset = try rpc("set_link_cover", ["id": saved["id"]!, "source_url": source.absoluteString,
                                              "mode": NSNull(), "images": ["custom": NSNull()]], helper: helper, vault: vault)
        let fallback = try JSONDecoder().decode(Capture.self, from: JSONSerialization.data(withJSONObject: reset))
        precondition(fallback.link_cover == nil && LinkCoverSource.custom.image(in: fallback) == nil)
        precondition(LinkCoverSource.image(in: fallback, preferred: .screenshot) == LinkCoverSource.page.image(in: fallback))
        precondition(LinkTitleVisibility.always.visible(layoutShowsNames: false))
        precondition(!LinkTitleVisibility.hidden.visible(layoutShowsNames: true))
        print("Page image, website screenshot, and typed cover selection passed")
        print("Capture and WebKit followed the same-origin redirect to \(final.path)")
    }

    static func verify(_ record: [String: Any], source: URL) {
        precondition(record["url"] as? String == source.absoluteString)
        precondition(record["title"] as? String == "Redirected fixture")
        let body = record["body"] as! String
        precondition(body.contains("The offline paragraph survives shutdown."))
        precondition(!body.contains("Navigation noise") && !body.contains("dataset.live"))
    }

    static func rpc(_ op: String, _ args: [String: Any], helper: String, vault: String) throws -> Any {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: helper)
        process.arguments = ["rpc", "--vault", vault]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: ["op": op, "args": args]))
        try input.fileHandleForWriting.close()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
        return try JSONSerialization.jsonObject(with: data)
    }
}
