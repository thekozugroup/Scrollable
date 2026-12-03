import AppKit
import Foundation

@main
struct LinkDraftFixtures {
    @MainActor static func main() async throws {
        let mode = CommandLine.arguments[1]
        let url = CommandLine.arguments[2]
        let vault = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
        if mode == "online" {
            let model = LibraryModel()
            precondition(model.vault.standardizedFileURL == vault.standardizedFileURL)
            try await model.persistDraft(["title": url, "url": url, "kind": "link", "body": "Manual note stays separate"], id: nil)
        }
        let data = try await VaultRPC.call("list", ["scope": "all"], vault: vault)
        let captures = try JSONDecoder().decode([Capture].self, from: data)
        guard let item = captures.first(where: { $0.url == url }) else { fatalError("link missing") }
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
