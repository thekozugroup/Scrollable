import Foundation

enum AgentSelectionFixtures {
    static func run(in directory: URL) async throws {
        let vault = directory.appendingPathComponent("Agent Selection Vault", isDirectory: true)
        let first = directory.appendingPathComponent("agent-first.txt")
        let second = directory.appendingPathComponent("agent-second.txt")
        let bytes = [Data("original one".utf8), Data("original two".utf8)]
        try bytes[0].write(to: first)
        try bytes[1].write(to: second)
        let note = try await save([
            "title": "Synthetic note", "body": "Note body 🧪\nSecond line", "kind": "note",
            "user_note": "Separate note\nwith é",
            "preference": "dislike", "tags": ["notes"], "spaces": ["Research"]
        ], vault: vault)
        let post = try await save([
            "title": "Synthetic post", "body": "Post body é", "kind": "post",
            "preference": "like", "tags": ["media", "fixture"], "spaces": ["Research", "Archive"],
            "attachments": [first, second].map { ["path": $0.path, "kind": "text", "original_filename": "same.txt"] }
        ], vault: vault)
        let noteDate = post.created_at - 86_400
        _ = try await VaultRPC.call("set_capture_date", ["id": note.id, "created_at": noteDate,
                                                        "if_created_at": note.created_at], vault: vault)
        for annotation: [String: Any] in [
            ["id": note.id, "kind": "highlight", "text": "", "page": 0, "start": 3, "length": 4, "quote": "One\nTwo"],
            ["id": note.id, "kind": "comment", "text": "Remember this", "start": 8, "length": 2, "quote": "🧪"],
            ["id": note.id, "kind": "comment", "text": "Unanchored comment"]
        ] {
            _ = try await VaultRPC.call("add_annotation", annotation, vault: vault)
        }
        let ids = [post.id, note.id]
        let formatter = CaptureMarkdown(vault: vault)
        let dates = [post.created_at, noteDate].map {
            Date(timeIntervalSince1970: Double($0)).formatted(.iso8601.year().month().day().dateSeparator(.dash))
        }
        let markdown = try await formatter.render(ids)
        for value in [post.id, note.id, "Note body 🧪", "Post body é", "Preference: dislike",
                      "Preference: like", "Tags: media, fixture", "Spaces: Research, Archive"] {
            precondition(markdown.contains(value), "\(value) is missing from Markdown")
        }
        precondition(markdown.range(of: post.id)!.lowerBound < markdown.range(of: note.id)!.lowerBound)
        precondition(markdown.components(separatedBy: "\n").filter { $0.hasPrefix("Saved: ") } == dates.map { "Saved: " + $0 })

        for text in ["#### Highlight", "Page: 1", "UTF-16 offset: 3", "UTF-16 length: 4", "> One\n> Two", "#### Comment", "Remember this", "> 🧪", "Unanchored comment", "Separate note", "Attachment: same.txt"] {
            precondition(markdown.contains(text), "Missing copied context: \(text)")
        }

        let linkCapture = try await save([
            "title": "Saved link", "url": "https://example.com/start", "body": "My note about the colors",
            "preference": "dislike", "reader_article": ["source_url": "https://example.com/start",
            "final_url": "https://example.com/article", "text": "Cached paper sample"]
        ], vault: vault)
        let context = try await formatter.render([linkCapture.id])
        for field in ["My note about the colors", "Cached paper sample", "Preference: dislike", "https://example.com/start"] {
            precondition(context.contains(field))
        }
        var additionalIDs = [linkCapture.id]
        for index in 1...16 {
            let capture = try await save(["title": "Batch note \(index)", "body": "Body \(index)", "kind": "note"], vault: vault)
            additionalIDs.append(capture.id)
        }
        let batch = try await formatter.render(additionalIDs)
        precondition(batch.contains("Body 16") && !batch.contains(vault.path))
        print("Capture clipboard fixtures passed: source order, notes, preferences, attachments, and annotations.")
    }

    private static func save(_ fields: [String: Any], vault: URL) async throws -> Capture {
        let data = try await VaultRPC.call("save", fields, vault: vault)
        return try JSONDecoder().decode(Capture.self, from: data)
    }

}
