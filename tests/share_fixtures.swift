import AppKit
import UniformTypeIdentifiers

@main
struct ShareFixtures {
    @MainActor
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let inbox = root.appendingPathComponent("inbox", isDirectory: true)
        let source = root.appendingPathComponent("Shared.txt")
        let expected = Data(repeating: 0x5A, count: 2 * 1024 * 1024 + 31)
        try expected.write(to: source)

        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(object: source as NSURL)]
        guard let staged = try await ShareDraft.loadAttachment([item], in: inbox) else {
            fatalError("File URL did not produce an attachment")
        }
        precondition(SharedAttachment.next(in: inbox) == nil)
        let published = try staged.publish()
        try FileManager.default.removeItem(at: source)
        let recovered = try SharedAttachment.resolve(published.launchURL, in: inbox)
        let bytes = try Data(contentsOf: recovered.file)
        precondition(bytes == expected && SharedAttachment.next(in: inbox)?.id == recovered.id)
        let id = published.id.uuidString
        for candidate in [
            "scrollable://share/\(id)?path=/etc/passwd",
            "scrollable://share/\(id)#extra",
            "scrollable://share:80/\(id)",
            "scrollable://other@share/\(id)",
            "scrollable://share/../\(id)",
            "scrollable://share/not-a-uuid",
            "file://share/\(id)"
        ] {
            precondition((try? SharedAttachment.resolve(URL(string: candidate)!, in: inbox)) == nil, candidate)
        }
        try recovered.discard()
        precondition(SharedAttachment.next(in: inbox) == nil)
        precondition((try? SharedAttachment.resolve(published.launchURL, in: inbox)) == nil)

        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X0ScAAAAASUVORK5CYII=")!
        let imageSource = root.appendingPathComponent("Synthetic.png")
        try png.write(to: imageSource)
        let image = NSItemProvider()
        image.suggestedName = "Screenshot"
        image.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) { completion in
            completion(imageSource, false, nil)
            return nil
        }
        item.attachments = [image]
        guard let stagedImage = try await ShareDraft.loadAttachment([item], in: inbox) else {
            fatalError("PNG provider did not produce an attachment")
        }
        let imageBytes = try Data(contentsOf: stagedImage.file)
        precondition(imageBytes == png && stagedImage.file.lastPathComponent == "Screenshot.png")
        try stagedImage.discard()
        precondition(SharedAttachment.next(in: inbox) == nil)

        let manager = FileManager.default
        let sourceLink = root.appendingPathComponent("source-link")
        try manager.createSymbolicLink(at: sourceLink, withDestinationURL: imageSource)
        precondition((try? SharedAttachment.stage(sourceLink, in: inbox)) == nil)
        precondition((try? SharedAttachment.stage(root, in: inbox)) == nil)

        let forgedID = UUID()
        let forgedDirectory = inbox.appendingPathComponent(forgedID.uuidString)
        try manager.createSymbolicLink(at: forgedDirectory, withDestinationURL: root)
        precondition((try? SharedAttachment.resolve(forgedID, in: inbox)) == nil)
        try manager.removeItem(at: forgedDirectory)
        try manager.createDirectory(at: forgedDirectory, withIntermediateDirectories: false)
        try manager.createSymbolicLink(at: forgedDirectory.appendingPathComponent("attachment.png"), withDestinationURL: imageSource)
        precondition((try? SharedAttachment.resolve(forgedID, in: inbox)) == nil)
        precondition(SharedAttachment.next(in: inbox) == nil)

        let outsideName = try SharedAttachment.stage(imageSource, name: "../outside.png", in: inbox)
        precondition(outsideName.file.lastPathComponent == "Attachment")
        try outsideName.discard()
        precondition(!manager.fileExists(atPath: inbox.appendingPathComponent("outside.png").path))

        let oversized = root.appendingPathComponent("oversized")
        try Data().write(to: oversized)
        let handle = try FileHandle(forWritingTo: oversized)
        try handle.truncate(atOffset: UInt64(SharedAttachment.byteLimit) + 1)
        try handle.close()
        do {
            _ = try SharedAttachment.stage(oversized, in: inbox)
            fatalError("Oversized source was accepted")
        } catch let error as CocoaError {
            precondition(error.code == .fileWriteOutOfSpace)
        }
        let remaining = try manager.contentsOfDirectory(atPath: inbox.path)
        precondition(remaining == [forgedID.uuidString])

        item.attachments = [NSItemProvider(object: "Synthetic note" as NSString)]
        let textAttachment = try await ShareDraft.loadAttachment([item], in: inbox)
        let textDraft = await ShareDraft.load([item])
        precondition(textAttachment == nil && textDraft?.host == "capture")
        let textFields = textDraft.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
        precondition(textFields?.first { $0.name == "body" }?.value == "Synthetic note")
        item.attachments = [NSItemProvider(object: URL(string: "https://example.invalid/share")! as NSURL)]
        let webAttachment = try await ShareDraft.loadAttachment([item], in: inbox)
        let webDraft = await ShareDraft.load([item])
        precondition(webAttachment == nil && webDraft?.host == "capture")
        let webFields = webDraft.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
        precondition(webFields?.first { $0.name == "url" }?.value == "https://example.invalid/share")
        print("Share fixtures passed: file URL, PNG, recovery, parser, symlinks, size limit, text, web URL")
        if CommandLine.arguments.contains("--probe-host") {
            probeHost(imageSource)
        }
    }

    // Used only to enumerate proposals for synthetic data. No service is invoked.
    @MainActor
    private static func probeHost(_ file: URL) {
        let inputs: [(String, Any)] = [
            ("text", "Synthetic Scrollable probe"),
            ("web URL", URL(string: "https://example.invalid/share")!),
            ("PNG file", file)
        ]
        for (kind, item) in inputs {
            let count = NSSharingService.sharingServices(forItems: [item]).filter { $0.title == "Scrollable" }.count
            print("Host proposals for \(kind): \(count) named Scrollable")
        }
    }
}
