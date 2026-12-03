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
