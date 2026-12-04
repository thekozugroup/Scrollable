import AppKit
import Foundation

@main
struct LinkDraftFixtures {
    @MainActor static func main() async throws {
        let mode = CommandLine.arguments[1]
        let url = CommandLine.arguments[2]
        let vault = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
        if mode == "external" {
            let expectsCover = CommandLine.arguments[4] == "yes"
            let model = LibraryModel()
            precondition(model.vault.standardizedFileURL == vault.standardizedFileURL)
            var receipt: CaptureReceipt?
            model.presentCaptureReceipt = { receipt = $0 }
            try await model.persistDraft(["url": url, "kind": "link"], id: nil)
            guard let id = receipt?.captureID else { fatalError("link missing") }
            for _ in 0..<(expectsCover ? 60 : 4) {
                let data = try await VaultRPC.call("read", ["id": id], vault: vault)
                let capture = try JSONDecoder().decode(Capture.self, from: data)
                if let path = LinkCoverSource.page.image(in: capture) {
                    precondition(expectsCover && capture.file == nil)
                    let raster = InlineNoteImage.raster(try Data(contentsOf: URL(fileURLWithPath: path)))
                    precondition(raster?.width == 24 && raster?.height == 16)
                    print("Opt-in external cover stored as a page image")
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            precondition(!expectsCover, "external cover missing")
            print("A new link kept its cover unset with external downloads off")
            return
        }
        if mode == "online" {
            let model = LibraryModel()
            precondition(model.vault.standardizedFileURL == vault.standardizedFileURL)
            var receipt: CaptureReceipt?
            model.presentCaptureReceipt = { receipt = $0 }
            try await model.persistDraft(["title": url, "url": url, "kind": "link", "body": "Manual note stays separate"], id: nil)
            let first = receipt!
            precondition(!first.reused)
            try await model.persistDraft(["title": "Keep original title", "url": url + "?utm_source=fixture",
                                          "kind": "link", "tags": ["Reference"]], id: nil)
            precondition(receipt?.reused == true && receipt?.captureID == first.captureID)
        }
        let data = try await VaultRPC.call("list", ["scope": "all"], vault: vault)
        let captures = try JSONDecoder().decode([Capture].self, from: data)
        guard let item = captures.first(where: { $0.url == url }) else { fatalError("link missing") }
        precondition(captures.count == 1 && item.tags == ["Reference"])
        precondition(item.title == "Redirected fixture")
        precondition(item.body == "Manual note stays separate")
        let articleData = try await VaultRPC.call("reader_article", ["id": item.id], vault: vault)
        let article = try JSONSerialization.jsonObject(with: articleData) as! [String: Any]
        precondition(article["source_url"] as? String == url)
        precondition((article["final_url"] as? String)?.hasSuffix("/article") == true)
        precondition((article["text"] as? String)?.contains("The offline paragraph survives shutdown.") == true)
        print("native link draft \(mode) readback passed")
    }
}
