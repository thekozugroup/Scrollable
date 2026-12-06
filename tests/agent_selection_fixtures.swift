import Foundation
import SwiftUI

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
        let selection = AgentSelection(vault: vault, ids: [post.id, note.id])
        let ids = try await selection.captureIDs()
        precondition(ids == [post.id, note.id])
        let space = try await AgentSelection(vault: vault, space: "Research").captureIDs()
        precondition(Set(space) == Set(ids))
        _ = try await VaultRPC.call("create_stack", ["ids": ids, "name": "References"], vault: vault)
        let membership = try JSONDecoder().decode([String: String].self, from:
            await VaultRPC.call("list_stacks", [:], vault: vault))
        let stackSelection = AgentSelection(vault: vault, stack: membership[post.id]!)
        let stackIDs = try await stackSelection.captureIDs()
        precondition(stackIDs == ids)
        _ = try await VaultRPC.call("update", ["id": note.id, "trashed": true], vault: vault)
        let active = try await stackSelection.captureIDs()
        precondition(active == [post.id])
        _ = try await VaultRPC.call("update", ["id": note.id, "trashed": false], vault: vault)
        let question = "What do these captures show?"
        let dates = [post.created_at, noteDate].map {
            Date(timeIntervalSince1970: Double($0)).formatted(.iso8601.year().month().day().dateSeparator(.dash))
        }
        let markdown = try await selection.markdown(ids, question: question)
        precondition(markdown.hasSuffix("## Question\n\n" + question))
        for value in [question, post.id, note.id, "Note body 🧪", "Post body é", "Preference: dislike",
                      "Preference: like", "Tags: media, fixture", "Spaces: Research, Archive"] {
            precondition(markdown.contains(value), "\(value) is missing from Markdown")
        }
        precondition(markdown.range(of: post.id)!.lowerBound < markdown.range(of: note.id)!.lowerBound)
        precondition(markdown.components(separatedBy: "\n").filter { $0.hasPrefix("Saved: ") } == dates.map { "Saved: " + $0 })

        let destination = try await selection.exportFolder(ids, question: "  \(question)  ", in: directory)
        precondition(destination.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL)
        precondition(destination.lastPathComponent.hasPrefix("Scrollable context "))
        let folderEntries = try FileManager.default.contentsOfDirectory(atPath: destination.path)
        precondition(Set(folderEntries) == ["context.md", "sources.json", "handoff.json", "attachments"])
        let exportedMarkdown = try String(contentsOf: destination.appendingPathComponent("context.md"), encoding: .utf8)
        precondition(!exportedMarkdown.contains(question) && exportedMarkdown.contains("Note body 🧪"))
        precondition(exportedMarkdown.components(separatedBy: "\n").filter { $0.hasPrefix("Saved: ") } == dates.map { "Saved: " + $0 })
        for text in ["#### Highlight", "Page: 1", "UTF-16 offset: 3", "UTF-16 length: 4", "> One\n> Two", "#### Comment", "Remember this", "> 🧪", "Unanchored comment"] {
            precondition(markdown.contains(text) && exportedMarkdown.contains(text), "Missing annotation field: \(text)")
        }
        let manifestURL = destination.appendingPathComponent("sources.json")
        let manifestBytes = try Data(contentsOf: manifestURL)
        let manifest = try JSONDecoder().decode([Record].self, from: manifestBytes)
        precondition(manifest.map(\.id) == ids)
        precondition(manifest.map(\.created_at) == [post.created_at, noteDate])
        let openURIs = ids.map { "scrollable://open/" + $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }
        precondition(manifest.map(\.open_uri) == openURIs && openURIs.allSatisfy { exportedMarkdown.contains($0) })
        precondition(manifest.map(\.body) == ["Post body é", "Note body 🧪\nSecond line"])
        precondition(manifest.map(\.user_note) == [nil, "Separate note\nwith é"])
        precondition(manifestBytes.range(of: Data(vault.path.utf8)) == nil)
        precondition(manifest.map(\.preference) == ["like", "dislike"])
        precondition(manifest[0].tags == post.tags && manifest[0].spaces == post.spaces)
        let paths = manifest[0].attachments.map(\.path)
        precondition(paths == ["attachments/1-1-same.txt", "attachments/1-2-same.txt"])
        precondition(manifest[0].attachments.map(\.mimeType) == ["text/plain", "text/plain"])
        precondition(paths.allSatisfy { exportedMarkdown.contains($0) })
        let copies = try paths.map { try Data(contentsOf: destination.appendingPathComponent($0)) }
        let originals = try [first, second].map { try Data(contentsOf: $0) }
        precondition(copies == bytes && originals == bytes)
        precondition(!exportedMarkdown.contains(vault.path))
        let receiptBytes = try Data(contentsOf: destination.appendingPathComponent("handoff.json"))
        let receipt = try JSONDecoder().decode(Receipt.self, from: receiptBytes)
        let selectedVault = try await VaultRPC.call("vault_identity", [:], vault: vault)
        let actualVault = try JSONDecoder().decode(VaultIdentity.self, from: selectedVault)
        precondition(receipt.version == 1 && receipt.captureIDs == ids && receipt.task == question && receipt.vaultID == actualVault.id)
        precondition(receipt.contextPath == "context.md" && receipt.sourcesPath == "sources.json")
        precondition(ISO8601DateFormatter().date(from: receipt.preparedAt) != nil)
        precondition(receiptBytes.range(of: Data(vault.path.utf8)) == nil)

        let link = try await selection.handoff(ids)
        let draft = try await selection.handoffPrompt(ids, question: "  Why these?  ")
        precondition(draft.hasPrefix("Why these?\n\nscrollable://handoff/") && !draft.contains(vault.path))
        let uri = URL(string: link)!
        precondition(uri.host == "handoff")
        let resolved = try await VaultRPC.call("read_handoff", ["id": uri.lastPathComponent], vault: vault)
        let read = try JSONDecoder().decode(Handoff.self, from: resolved)
        precondition(read.items.map(\.id) == ids)

        let linkCapture = try await save([
            "title": "Saved link", "url": "https://example.com/start", "body": "My note about the colors",
            "preference": "dislike", "reader_article": ["source_url": "https://example.com/start",
            "final_url": "https://example.com/article", "text": "Cached paper sample"]
        ], vault: vault)
        let context = try await selection.markdown([linkCapture.id], question: "")
        for field in ["My note about the colors", "Cached paper sample", "Preference: dislike", "https://example.com/start"] {
            precondition(context.contains(field))
        }
        var additionalIDs = [linkCapture.id]
        for index in 1...16 {
            let capture = try await save(["title": "Batch note \(index)", "body": "Body \(index)", "kind": "note"], vault: vault)
            additionalIDs.append(capture.id)
        }
        let linkExport = try await selection.exportFolder(additionalIDs, question: " \n ", in: directory)
        let linkEntries = try FileManager.default.contentsOfDirectory(atPath: linkExport.path)
        precondition(Set(linkEntries) == ["context.md", "sources.json", "handoff.json"])
        let linkReceipt = try JSONDecoder().decode(Receipt.self, from: Data(contentsOf: linkExport.appendingPathComponent("handoff.json")))
        precondition(linkReceipt.task == nil && linkReceipt.captureIDs == additionalIDs)
        let linkManifestBytes = try Data(contentsOf: linkExport.appendingPathComponent("sources.json"))
        let linkManifest = try JSONDecoder().decode([Record].self, from: linkManifestBytes)
        precondition(linkManifest.map(\.id) == additionalIDs && linkManifest[0].body == "My note about the colors")
        precondition(linkManifest[0].reader_article?.text == "Cached paper sample")
        precondition(linkManifest.last?.body == "Body 16")

        let failed = directory.appendingPathComponent("Incomplete Export", isDirectory: true)
        do {
            let incomplete = [post.id] + Array(additionalIDs.prefix(15)) + ["missing-fixture"]
            try await selection.export(incomplete, question: "", to: failed)
            preconditionFailure("Missing captures must fail the export")
        } catch {
            precondition(!FileManager.default.fileExists(atPath: failed.path))
        }
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        precondition(!leftovers.contains { $0.hasPrefix(".scrollable-export-") })
        if let backup = ProcessInfo.processInfo.environment["SCROLLABLE_BUILD144_MIXED_VAULT"] {
            try await checkImportedPDF(backup: backup, directory: directory)
        }
        try await checkDraftActions()
        print("Agent draft fixtures passed: URL composition, invalid recipients, and clipboard-only isolation.")
        print("Agent selection fixtures passed: Markdown, ordered structured sources and originals, local handoff, and export rollback.")
    }

    private static func checkImportedPDF(backup: String, directory: URL) async throws {
        let vault = directory.appendingPathComponent("Imported PDF Vault")
        let id = "cap_1D1083DB10C34EF8A020"
        _ = try await VaultRPC.call("resurf_import", ["path": backup], vault: vault)
        let raw = try await VaultRPC.call("read", ["id": id], vault: vault)
        let capture = try JSONDecoder().decode(Capture.self, from: raw)
        let kinds = capture.attachments?.map(\.kind) ?? []
        precondition(kinds.first == "pdf" && kinds.contains("pdf_thumbnail"))
        let originals = try await PostReader<EmptyView>.load(id: id, vault: vault)
        precondition(originals.map(\.kind) == ["pdf"])
        let selection = AgentSelection(vault: vault, ids: [id])
        let markdown = try await selection.markdown([id], question: "")
        precondition(!markdown.contains("thumb.png") && !markdown.contains("extracted-text.txt"))
        let destination = directory.appendingPathComponent("Imported PDF Export")
        try await selection.export([id], question: "", to: destination)
        let manifest = try JSONDecoder().decode([Record].self, from: Data(contentsOf: destination.appendingPathComponent("sources.json")))
        let paths = manifest.flatMap(\.attachments).map(\.path)
        precondition(paths.count == 1 && paths[0].hasSuffix(".pdf"))
        precondition(manifest[0].attachments.map(\.mimeType) == ["application/pdf"])
        let exported = try Data(contentsOf: destination.appendingPathComponent(paths[0]))
        let original = try Data(contentsOf: URL(fileURLWithPath: capture.file!))
        precondition(exported == original)
        print("Imported PDF fixture passed: reader and agent export expose only the original.")
    }

    @MainActor
    private static func checkDraftActions() async throws {
        let prompt = "Review é 🧪 + & # ? % /\nSecond line = keep"
        var copied: [String] = []
        var opened: [AgentDraftRecipient] = []
        let copy: (String) -> Void = { copied.append($0) }
        let open: (AgentDraftRecipient, URL?) async throws -> Void = { recipient, url in
            switch recipient {
            case .codex:
                precondition(copied.last == prompt && url == nil)
            case .chatGPTBrowser:
                precondition(copied.last == prompt && url?.absoluteString == "https://chatgpt.com/")
            case .claude, .cursor, .vsCode:
                let route = recipient.promptRoute!
                let parts = URLComponents(url: url!, resolvingAgainstBaseURL: false)!
                precondition(parts.queryItems == [URLQueryItem(name: route.key, value: prompt)])
                precondition(url!.absoluteString.hasPrefix(route.base + "?"))
                precondition(url!.absoluteString.contains("%2B") && parts.fragment == nil)
            }
            opened.append(recipient)
        }
        _ = try await AgentDraftAction.copy.perform(prompt, copy: copy, open: open)
        precondition(copied == [prompt] && opened.isEmpty)
        for recipient in AgentDraftRecipient.allCases {
            _ = try await AgentDraftAction.open(recipient).perform(prompt, copy: copy, open: open)
        }
        precondition(opened == AgentDraftRecipient.allCases && copied == [prompt, prompt, prompt])
        precondition(AgentDraftRecipient(rawValue: "https://example.invalid") == nil)
        precondition(AgentDraftRecipient.claude.draftURL(prompt: " ") == nil)
        precondition(AgentDraftRecipient.cursor.draftURL(prompt: String(repeating: "🐋", count: 950)) == nil)
        let oversized = String(repeating: "x", count: 14_001)
        _ = try await AgentDraftAction.open(.claude).perform(oversized, copy: copy, open: open)
        precondition(copied.last == oversized && opened == AgentDraftRecipient.allCases)
        let failure: (AgentDraftRecipient, URL?) async throws -> Void = { _, _ in
            throw LibraryFailure("Synthetic unavailable recipient")
        }
        for recipient in [AgentDraftRecipient.vsCode, .codex, .chatGPTBrowser] {
            let before = copied.count
            _ = try await AgentDraftAction.open(recipient).perform(prompt, copy: copy, open: failure)
            precondition(copied.count == before + 1 && copied.last == prompt)
        }
        do {
            _ = try await AgentDraftAction.open(.chatGPTBrowser).perform(prompt, copy: { _ in
                throw LibraryFailure("Clipboard unavailable")
            }, open: { _, _ in preconditionFailure("Copy failed; browser must stay closed") })
            preconditionFailure("Expected clipboard failure")
        } catch is LibraryFailure {}
    }

    private static func save(_ fields: [String: Any], vault: URL) async throws -> Capture {
        let data = try await VaultRPC.call("save", fields, vault: vault)
        return try JSONDecoder().decode(Capture.self, from: data)
    }

    private struct Record: Decodable {
        struct Attachment: Decodable {
            let path: String
            let mimeType: String
        }
        let id: String
        let open_uri: String
        let created_at: Int
        let body: String
        let user_note: String?
        let reader_article: Capture.ReaderArticle?
        let preference: String
        let tags: [String]
        let spaces: [String]
        let attachments: [Attachment]
    }

    private struct Handoff: Decodable {
        struct Item: Decodable { let id: String }
        let items: [Item]
    }

    private struct VaultIdentity: Decodable { let id: String }

    private struct Receipt: Decodable {
        let version: Int
        let captureIDs: [String]
        let contextPath: String
        let sourcesPath: String
        let preparedAt: String
        let task: String?
        let vaultID: String
    }
}
