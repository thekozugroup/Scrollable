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
        let pdf = PDFDocument()
        pdf.insert(PDFPage(image: NSImage(size: NSSize(width: 32, height: 32), flipped: false) { rect in
            NSColor.black.setFill()
            rect.fill()
            return true
        })!, at: 0)
        precondition(pdf.write(to: file))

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
        print("PDF Share dispatch, durable vault routing, concurrent delivery, and store receipt replay passed")
    }

    private static func list(_ vault: URL) async throws -> [Capture] {
        let data = try await VaultRPC.call("list", [:], vault: vault)
        return try JSONDecoder().decode([Capture].self, from: data)
    }
}
