import AppKit
import PDFKit

@main
enum SharePDFFixture {
    @MainActor static func main() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let inbox = root.appendingPathComponent("inbox")
        let vault = root.appendingPathComponent("vault")
        let other = root.appendingPathComponent("other")
        let file = root.appendingPathComponent("Synthetic.pdf")
        let query = "quartzriverplume"
        try writePDF("Synthetic PDF text \(query)", to: file)

        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(object: file as NSURL)]
        let staged = try await ShareDraft.loadAttachment([item], in: inbox)!
        precondition(staged.directPDF)
        precondition(SharedAttachment.pending(in: inbox).isEmpty)
        let published = try staged.publish()
        let dispatched = try SharedAttachment.resolve(published.launchURL, in: inbox)
        precondition(dispatched.directPDF && SharedAttachment.next(in: inbox) == nil)
        precondition(SharedAttachment.pending(in: inbox).map(\.id) == [published.id])

        try Data().write(to: vault)
        do {
            try await dispatched.savePDF(to: vault)
            preconditionFailure("Saved into a blocked vault")
        } catch {
            precondition(FileManager.default.fileExists(atPath: dispatched.file.path))
        }
        try FileManager.default.removeItem(at: vault)

        async let first: SharedAttachment.SaveResult? = dispatched.savePDF(to: other)
        async let duplicate: SharedAttachment.SaveResult? = dispatched.savePDF(to: other)
        let (one, two) = try await (first, duplicate)
        precondition((one == nil) != (two == nil))
        let items = try await list(vault)
        let wrong = try await list(other)
        precondition(items.count == 1 && wrong.isEmpty)
        let result = (one ?? two)!
        precondition(result.id == items[0].id)
        precondition(result.vault.resolvingSymlinksInPath().path == vault.resolvingSymlinksInPath().path)
        precondition(items[0].title == "Synthetic.pdf" && items[0].kind == "pdf")
        precondition(items[0].body.contains(query))
        let sharedMatches = try await libraryWords(query, vault: vault)
        precondition(sharedMatches.map(\.id) == [result.id])
        let managed = try Data(contentsOf: URL(fileURLWithPath: items[0].file!))
        let original = try Data(contentsOf: file)
        precondition(managed == original && SharedAttachment.pending(in: inbox).isEmpty)

        // Simulate a lost app acknowledgement after the helper committed the same token.
        let replay = try SharedAttachment.stage(file, directPDF: true, in: inbox).publish()
        let token = "share-pdf-\(replay.id.uuidString.lowercased())-0"
        let request = root.appendingPathComponent("request.json")
        let paths = root.appendingPathComponent("paths.json")
        try JSONSerialization.data(withJSONObject: ["requestID": token, "items": [[
            "id": "pdf", "content": ["kind": "asset", "asset": [
                "attachmentID": "pdf", "filename": "Synthetic.pdf", "mimeType": "application/pdf"
            ]], "metadata": ["title": "Synthetic.pdf"]
        ]]]).write(to: request)
        try JSONSerialization.data(withJSONObject: ["pdf": file.path]).write(to: paths)
        let process = Process()
        process.executableURL = VaultRPC.helper
        process.arguments = ["capture", "submit", "--vault", vault.path, "--request", request.path,
                             "--attachment-paths", paths.path, "--json"]
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
        // Trash the capture to prove replay uses the receipt, rather than asset hash reuse.
        _ = try await VaultRPC.call("update", ["id": items[0].id, "trashed": true], vault: vault)
        try await replay.savePDF(to: vault)
        let active = try await list(vault)
        precondition(active.isEmpty && SharedAttachment.pending(in: inbox).isEmpty)

        item.attachments = [NSItemProvider(object: file as NSURL), NSItemProvider(object: file as NSURL)]
        let manual = try await ShareDraft.loadAttachment([item], in: inbox)!
        precondition(!manual.directPDF)
        try manual.discard()

        _ = try cliData(["file", file.path], vault: other)
        let bareFile = root.appendingPathComponent("Bare.pdf")
        try writePDF("Bare PDF text \(query)", to: bareFile)
        _ = try cliData(["file", bareFile.path, "--no-enrich"], vault: other)
        let cliCaptures = try await list(other)
        precondition(cliCaptures.count == 2)
        let enriched = cliCaptures.first { $0.title == "Synthetic.pdf" }!
        let bare = cliCaptures.first { $0.title == "Bare.pdf" }!
        precondition(enriched.kind == "pdf" && enriched.body.contains(query))
        precondition(bare.kind == "pdf" && bare.body.isEmpty)
        let bareManaged = try Data(contentsOf: URL(fileURLWithPath: bare.file!))
        let bareOriginal = try Data(contentsOf: bareFile)
        precondition(bareManaged == bareOriginal)
        let cliLibraryMatches = try await libraryWords(query, vault: other)
        precondition(cliLibraryMatches.map(\.id) == [enriched.id])
        let search = try cliData(["capture", "search", query, "--words-only"], vault: other)
        let hits = search["results"] as! [[String: Any]]
        precondition(hits.count == 1 && hits[0]["matchedField"] as? String == "Content")
        precondition((hits[0]["capture"] as? [String: Any])?["id"] as? String == enriched.id)
        print("PDF Share dispatch, durable vault routing, concurrent delivery, store receipt replay, and PDF text ingestion passed")
    }

    @MainActor private static func writePDF(_ text: String, to file: URL) throws {
        let canvas = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        let label = NSTextField(labelWithString: text)
        label.frame = canvas.bounds
        canvas.addSubview(label)
        try canvas.dataWithPDF(inside: canvas.bounds).write(to: file)
        precondition(PDFDocument(url: file)?.page(at: 0)?.string?.contains(text) == true)
    }

    private static func libraryWords(_ query: String, vault: URL) async throws -> [Capture] {
        struct Page: Decodable { let items: [Capture] }
        let data = try await VaultRPC.call("library_page", ["query": query, "kind": "pdf"], vault: vault)
        return try JSONDecoder().decode(Page.self, from: data).items
    }

    private static func cliData(_ args: [String], vault: URL) throws -> [String: Any] {
        let process = Process()
        process.executableURL = VaultRPC.helper
        process.arguments = args + ["--vault", vault.path, "--json"]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let bytes = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0, String(decoding: bytes, as: UTF8.self))
        let response = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        return response["data"] as! [String: Any]
    }

    private static func list(_ vault: URL) async throws -> [Capture] {
        let data = try await VaultRPC.call("list", [:], vault: vault)
        return try JSONDecoder().decode([Capture].self, from: data)
    }
}
