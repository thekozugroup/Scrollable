import Foundation

@main
struct LinkDraftFixtures {
    @MainActor static func main() async throws {
        let vault = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let model = LibraryModel(vault: vault)
        let source = "https://github.com/example/inspiration"
        var receipt: CaptureReceipt?
        model.presentCaptureReceipt = { receipt = $0 }
        try await model.persistDraft(["title": "Reference repository", "url": source, "kind": "link",
                                      "body": "Source context"], id: nil)
        guard let first = receipt, !first.reused else { fatalError("Link was not saved") }
        try await model.persistDraft(["url": source + "?utm_source=fixture", "kind": "link",
                                      "tags": ["Reference"]], id: nil)
        precondition(receipt?.reused == true && receipt?.captureID == first.captureID)
        let data = try await VaultRPC.call("read", ["id": first.captureID], vault: vault)
        let saved = try JSONDecoder().decode(Capture.self, from: data)
        precondition(saved.url == source && saved.title == "Reference repository" && saved.body == "Source context")
        precondition(saved.tags == ["Reference"] && saved.reader_article == nil)
        print("Project link capture passed: source, title, duplicate reuse, and tags.")
    }
}
