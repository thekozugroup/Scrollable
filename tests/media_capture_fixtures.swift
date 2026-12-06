import AppKit
import PDFKit
import SwiftUI

@main
struct MediaCaptureFixtures {
    @MainActor
    static func main() async throws {
        precondition(ShortcutAction.quickCapture.defaultBinding?.label == "⇧⌘C")
        precondition(ShortcutAction.spotlightSearch.defaultBinding?.label == "⇧⌘F")
        precondition(ShortcutAction.quickScreenshot.defaultBinding?.label == "⇧⌘2")
        NSApplication.shared.setActivationPolicy(.prohibited)
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let pdf = directory.appendingPathComponent("fixture.pdf")
        let png = directory.appendingPathComponent("fixture.png")
        let text = directory.appendingPathComponent("fixture.txt")
        try writePDF(pdf)
        try writePNG(png)
        try await checkReceipt(directory, png: png)
        try checkSocialDraft()
        try await checkSocialLinkChoice(directory)

        try "Synthetic text attachment".write(to: text, atomically: true, encoding: .utf8)
        try await checkLibraryImport(directory, png: png, pdf: pdf)

        let mixed = [pdf, png, text]
        let originals = try mixed.map { try Data(contentsOf: $0) }
        let extra = (1...3).map { directory.appendingPathComponent("extra-\($0).txt") }
        for file in extra {
            try "Extra synthetic capture".write(to: file, atomically: true, encoding: .utf8)
        }

        let vault = directory.appendingPathComponent("Synthetic Vault", isDirectory: true)
        let review = MediaCaptureReview(vault: vault, destination: nil)
        precondition(review.files.isEmpty && !review.grouped)
        review.add(mixed + extra)
        precondition(review.files == mixed + extra && review.previews[png] != nil)
        let separateErrors = await MediaCaptureReview.persist(
            files: review.files, grouped: review.grouped, title: review.title, destination: nil, vault: vault
        )
        precondition(separateErrors.errors.isEmpty, separateErrors.errors.joined(separator: "\n"))
        let separate = try await captures(vault: vault)
        precondition(separate.count == 6 && separate.allSatisfy { $0.kind != "post" && $0.file != nil })
        precondition(Set(separate.map(\.title)).isSuperset(of: ["extra-1", "extra-2", "extra-3"]))
        let imageCapture = separate.first { $0.title == "fixture" && $0.kind == "image" }!
        let managedImage = URL(fileURLWithPath: imageCapture.file!)
        let originalGet = try helperJSON(["capture", "get", imageCapture.id, "--json"], vault: vault)
        verifyFileSource(originalGet, id: imageCapture.id)
        let renamed = "PickerProvenanceProbe"
        _ = try await VaultRPC.call("update", ["id": imageCapture.id, "title": renamed], vault: vault)
        let managedImageAfterEdit = try Data(contentsOf: managedImage)
        let originalImageAfterEdit = try Data(contentsOf: png)
        precondition(managedImageAfterEdit == originals[1] && originalImageAfterEdit == originals[1])
        let imageGet = try helperJSON(["capture", "get", imageCapture.id, "--json"], vault: vault)
        verifyFileSource(imageGet, id: imageCapture.id)
        let imageFind = try helperJSON(["capture", "find", renamed, "--words-only", "--json"], vault: vault)
        verifyFileSource(imageFind, id: imageCapture.id)
        for (name, arguments): (String, [String: Any]) in [
            ("scrollable_find", ["query":renamed, "include":"summary", "words_only":true]),
            ("scrollable_get", ["ids":[imageCapture.id]])
        ] {
            let request: [String: Any] = ["jsonrpc":"2.0", "id":1, "method":"tools/call",
                "params":["name":name, "arguments":arguments]]
            let result = try helperJSON(["mcp", "serve"], vault: vault,
                input: JSONSerialization.data(withJSONObject: request) + Data([10]))
            let response = result["result"] as! [String: Any]
            verifyFileSource(response["structuredContent"] as! [String: Any], id: imageCapture.id)
        }

        // Review order intentionally differs from the original picker order.
        review.files = [png, text, pdf]
        review.grouped = true
        let groupErrors = await MediaCaptureReview.persist(
            files: review.files, grouped: review.grouped, title: "Mixed post", destination: nil, vault: vault
        )
        precondition(groupErrors.errors.isEmpty, groupErrors.errors.joined(separator: "\n"))
        let all = try await captures(vault: vault)
        precondition(all.count == 7)
        let posts = all.filter { $0.kind == "post" }
        precondition(posts.count == 1 && posts[0].title == "Mixed post")
        let groupBody = posts[0].body
        let firstText = groupBody.range(of: "Synthetic text attachment")!
        let secondText = groupBody.range(of: "Synthetic PDF attachment")!
        precondition(firstText.lowerBound < secondText.lowerBound)
        let searchable = try await VaultRPC.call("list", ["query":"PDF attachment", "kind":"post"], vault: vault)
        let found = try JSONDecoder().decode([Capture].self, from: searchable)
        precondition(found.map(\.id) == [posts[0].id])
        let semantic = try await VaultRPC.call("semantic_documents", ["kind":"post"], vault: vault)
        let documents = try JSONDecoder().decode([SemanticDocument].self, from: semantic)
        precondition(documents.count == 1 && documents[0].body == groupBody)
        let query = "PDF attachment"
        let cli = try helperJSON(["capture", "find", query, "--type", "post", "--words-only", "--json"], vault: vault)
        verifyGroupedMatch(cli, id: posts[0].id)
        let call: [String: Any] = ["jsonrpc":"2.0", "id":1, "method":"tools/call",
            "params":["name":"scrollable_find", "arguments":["query":query, "types":["post"], "include":"summary", "words_only":true]]]
        let mcp = try helperJSON(["mcp", "serve"], vault: vault, input: JSONSerialization.data(withJSONObject: call) + Data([10]))
        let response = mcp["result"] as! [String: Any]
        verifyGroupedMatch(response["structuredContent"] as! [String: Any], id: posts[0].id)
        let reopened = try await PostReader<EmptyView>.load(id: posts[0].id, vault: vault)
        precondition(reopened.map(\.kind) == ["image", "text", "pdf"])
        precondition(reopened.first?.path == posts[0].file)
        let managed = reopened.compactMap(\.fileURL)
        precondition(managed.count == 3 && managed.allSatisfy { $0.path.hasPrefix(vault.path + "/") })

        let saved = try managed.map { try Data(contentsOf: $0) }
        precondition(saved == [originals[1], originals[2], originals[0]])
        let image = NSImage(contentsOf: managed[0])
        precondition(image?.representations.first?.pixelsWide == 64)
        precondition(image?.representations.first?.pixelsHigh == 32)
        let note = try ContentExtraction.readText(managed[1])
        precondition(note == "Synthetic text attachment")
        let pdfView = PDFView()
        pdfView.document = PDFDocument(url: managed[2])
        precondition(pdfView.document?.pageCount == 1)
        precondition(pdfView.document?.page(at: 0)?.string?.contains("Synthetic PDF attachment") == true)
        let originalsAfter = try mixed.map { try Data(contentsOf: $0) }
        precondition(originalsAfter == originals)
        let unreadable = directory.appendingPathComponent("Unreadable.pdf")
        let invalidPDF = Data("This is not a PDF".utf8)
        try invalidPDF.write(to: unreadable)
        let partial = await MediaCaptureReview.persist(files: [unreadable, text], grouped: true,
            title: "Unreadable PDF with text", destination: nil, vault: vault)
        precondition(partial.saved == [unreadable, text] && partial.errors.isEmpty)
        let partialCapture = try JSONDecoder().decode(Capture.self, from: partial.capture!)
        precondition(partialCapture.body == "Synthetic text attachment")
        let originalPDF = try Data(contentsOf: URL(fileURLWithPath: partialCapture.file!))
        precondition(originalPDF == invalidPDF)

        let panelText = directory.appendingPathComponent("direction.png")
        let canvas = NSImage(size: NSSize(width: 700, height: 150), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            ("Botanical specimens" as NSString).draw(at: NSPoint(x: 22, y: 42),
                withAttributes: [.font: NSFont.systemFont(ofSize: 54), .foregroundColor: NSColor.black])
            return true
        }
        let drawing = NSBitmapImageRep(data: canvas.tiffRepresentation!)!
        try drawing.representation(using: .png, properties: [:])!.write(to: panelText)
        let ocr = await MediaCaptureReview.persist(files: [panelText, text], grouped: true,
            title: "Composition references", destination: nil, vault: vault)
        let ocrCapture = try JSONDecoder().decode(Capture.self, from: ocr.capture!)
        precondition(ocrCapture.body.localizedCaseInsensitiveContains("Botanical specimens"))

        let large = directory.appendingPathComponent("Long text.txt")
        try String(repeating: "👁", count: ContentExtraction.byteLimit / 4).write(to: large, atomically: true, encoding: .utf8)
        let bounded = await MediaCaptureReview.persist(files: [text, large, pdf], grouped: true,
            title: "Bounded media text", destination: nil, vault: vault)
        let boundedCapture = try JSONDecoder().decode(Capture.self, from: bounded.capture!)
        precondition(boundedCapture.body.utf8.count <= ContentExtraction.byteLimit)
        precondition(boundedCapture.body.hasPrefix("Synthetic text attachment\n\n") && boundedCapture.body.hasSuffix("👁"))
        precondition(boundedCapture.attachments?.count == 3)
        print("Media capture fixtures passed: six separate captures, searchable ordered media, and originals preserved after extraction failure.")
        try await screenshotReview(in: directory, png: png)
        try await AgentSelectionFixtures.run(in: directory)
    }

    private static func checkSocialDraft() throws {
        let source = "https://x.com/qa/status/144"
        let first = "https://pbs.twimg.com/media/first.jpg"
        let second = "https://pbs.twimg.com/media/second?format=png&name=orig"
        func draft(_ fields: [URLQueryItem], path: String = "") -> SocialCapture? {
            var parts = URLComponents()
            parts.scheme = "scrollable"
            parts.host = "social"
            parts.path = path
            parts.queryItems = fields
            return SocialCapture(route: parts.url!)
        }
        let post = URLQueryItem(name: "url", value: source)
        let image = URLQueryItem(name: "image", value: first)
        let valid = try requireSocialDraft(draft([post, image, .init(name: "image", value: second)]))
        precondition(valid.url.absoluteString == source && valid.handle == "@qa")
        precondition(valid.photos.map(\.absoluteString) == [first, second])
        precondition(draft([post, image], path: "/chrome")?.url == valid.url)
        precondition(draft([post, image], path: "/unknown") == nil)
        for invalid in [
            "https://elsewhere.invalid/media/test.jpg", "file:///tmp/example.png",
            "https://pbs.twimg.com:444/media/test.jpg", "https://pbs.twimg.com/media/%2e%2e/test.jpg",
            "https://pbs.twimg.com/media/test.jpg?token=secret", "https://pbs.twimg.com/media/test.jpg#fragment",
            "https://pbs.twimg.com/media/test?format=png&format=jpg"
        ] {
            precondition(draft([post, .init(name: "image", value: invalid)]) == nil)
        }
        precondition(draft([post, image, image]) == nil)
        precondition(draft([post, image, .init(name: "body", value: "unexpected")]) == nil)
        print("Social capture draft passed: bounded ordered photos and disallowed origins, parameters and paths.")
    }

    private static func requireSocialDraft(_ draft: SocialCapture?) throws -> SocialCapture {
        guard let draft else { throw LibraryFailure("The synthetic social capture draft was rejected.") }
        return draft
    }

    @MainActor
    private static func checkSocialLinkChoice(_ directory: URL) async throws {
        let model = LibraryModel()
        let vault = directory.appendingPathComponent("Social Link Choice Vault")
        let otherVault = directory.appendingPathComponent("Switched Social Vault")
        try model.switchVault(vault)
        let suite = "Scrollable.SocialFixture.\(UUID())"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }

        let canonical = URL(string: "https://x.com/qa/status/144")!
        let url = "https://www.twitter.com/qa/status/144/?tracking=1"
        let fields: [String: Any] = ["url": url, "kind": "link", "title": url, "body": "Keep this text",
                                           "tags": ["test"], "space": "Research", "triage": "archive"]
        func discover(_ source: URL) async -> [String] {
            precondition(source == canonical)
            return ["https://pbs.twimg.com/media/social-fixture.jpg?name=orig"]
        }
        let canceled = try await model.saveNewCapture(
            fields, preferences: preferences, discover: discover, choose: { _ in .back }
        )
        precondition(!canceled && preferences.string(forKey: SocialLinkPreference.key) == nil)
        let discarded = try await model.saveNewCapture(
            fields, preferences: preferences, discover: discover, choose: { _ in .discard }
        )
        precondition(discarded && preferences.string(forKey: SocialLinkPreference.key) == nil)
        let afterCancel = try await VaultRPC.call("count", [:], vault: vault)
        let count = try JSONDecoder().decode(Int.self, from: afterCancel)
        precondition(count == 0)

        do {
            _ = try await model.saveNewCapture(fields, preferences: preferences, discover: { source in
                try model.switchVault(otherVault)
                return await discover(source)
            }, choose: { _ in preconditionFailure("Stale review was presented") })
            preconditionFailure("A vault switch should invalidate discovery")
        } catch let error as LibraryFailure {
            precondition(error.localizedDescription.contains("library changed"))
        }
        try model.switchVault(vault)

        func seedPhoto(_ title: String) async throws -> String {
            let data = try await VaultRPC.call("save", ["title": title, "kind": "image"], vault: vault)
            return try JSONDecoder().decode(Capture.self, from: data).id
        }
        let reusedID = try await seedPhoto("Existing photo")
        let newID = try await seedPhoto("New photo")
        let anotherID = try await seedPhoto("Another new photo")
        var receipt: CaptureReceipt?
        model.presentCaptureReceipt = { receipt = $0 }
        let simulatedSave = { (capture: SocialCapture, destination: URL, metadata: [String: Any]) async throws -> SocialCapture.SaveResult in
            precondition(capture.url == canonical && destination == vault)
            precondition(metadata["title"] == nil && metadata["body"] as? String == "Keep this text")
            precondition(metadata["tags"] as? [String] == ["test"])
            precondition(metadata["spaces"] as? [String] == ["Research"])
            precondition(metadata["triage"] as? String == "archive")
            return SocialCapture.SaveResult(capture_ids: [reusedID, newID, anotherID], added: 2, reused: 1,
                                          first_added_id: newID, added_ids: [newID, anotherID])
        }
        let accepted = try await model.saveNewCapture(
            fields, preferences: preferences, discover: discover,
            choose: { _ in .save(.photos, remember: true) }, savePhotos: simulatedSave
        )
        precondition(accepted && preferences.string(forKey: SocialLinkPreference.key) == SocialLinkPreference.photos.rawValue)
        precondition(receipt?.captureID == newID && receipt?.reused == false)
        precondition(receipt?.savedCount == 2 && receipt?.savedMessage(destination: "Later") == "2 saved to Inbox")
        let batch = CaptureReceiptSession(receipt!, model: model)
        let tagged = await batch.apply(.tags(["batch-tag"]))
        precondition(tagged)
        func tags() async throws -> [[String]] {
            let data = try await VaultRPC.call("read_batch", ["ids": [reusedID, newID, anotherID]], vault: vault)
            return try JSONDecoder().decode([Capture].self, from: data).map(\.tags)
        }
        let updatedTags = try await tags()
        precondition(updatedTags == [[], ["batch-tag"], ["batch-tag"]])
        let undone = await batch.undo()
        let restoredTags = try await tags()
        precondition(undone && restoredTags == [[], [], []])
        let remembered = try await model.saveNewCapture(
            fields, preferences: preferences, discover: discover,
            choose: { _ in preconditionFailure("Remembered photo choice should skip the prompt") }, savePhotos: simulatedSave
        )
        precondition(remembered)
        print("Native social capture choice passed: cancel, vault change, draft metadata and remembered photos.")
    }

    @MainActor
    private static func checkReceipt(_ directory: URL, png: URL) async throws {
        let model = LibraryModel()
        var published: [CaptureReceipt?] = []
        model.presentCaptureReceipt = { published.append($0) }
        let root = directory.appendingPathComponent("Receipt Library")
        try model.switchVault(root)
        let library = model.spaceDragLibrary
        await model.saveSampledColor("#B46E42", in: root, library: library)
        let firstColor = published.last.flatMap { $0 }!
        precondition(firstColor.title == "#B46E42" && !firstColor.reused)
        await model.saveSampledColor("#b46e42", in: root, library: library)
        let repeatedColor = published.last.flatMap { $0 }!
        precondition(repeatedColor.captureID == firstColor.captureID && repeatedColor.reused)
        precondition(repeatedColor.savedMessage(destination: nil) == "Already saved")
        _ = try await VaultRPC.call("update", ["id": firstColor.captureID, "title": "Copper sample"], vault: root)
        let colorData = try await VaultRPC.call("read", ["id": firstColor.captureID], vault: root)
        let colorCapture = try JSONDecoder().decode(Capture.self, from: colorData)
        precondition(colorCapture.title == "Copper sample" && colorCapture.swatch?.hex == "#B46E42")
        let display = NSColor(colorCapture.swatch!.color).usingColorSpace(.sRGB)!
        precondition(abs(display.redComponent - 180.0 / 255) < 0.001 &&
                     abs(display.greenComponent - 110.0 / 255) < 0.001 &&
                     abs(display.blueComponent - 66.0 / 255) < 0.001)
        precondition(CaptureSwatch(hex: "#-12345") == nil && CaptureSwatch(hex: "#FFFF") == nil)
        try await model.persistDraft(["title": "Receipt note", "body": "Original body"], id: nil, keepReceipt: true)
        let receipt = published.last.flatMap { $0 }!
        precondition(receipt.persistent && !receipt.reused && receipt.vault == root)
        precondition(receipt.detail == "Note · 2 words")
        let imageAndText = "\(InlineNoteImage.Width.medium.marker)\r\nQA Prism Bitmap 1204"
        try await model.persistDraft(["title": "Image receipt", "body": imageAndText,
                                      InlineNoteImage.kind: png.path], id: nil, keepReceipt: true)
        precondition(published.last.flatMap { $0 }?.detail == "Note · 4 words")
        try await model.persistDraft(["title": "Image only", "body": InlineNoteImage.Width.full.marker,
                                      InlineNoteImage.kind: png.path], id: nil, keepReceipt: true)
        precondition(published.last.flatMap { $0 }?.detail == "Note · 0 words")
        precondition(receipt.savedMessage(destination: nil) == "Saved to Inbox")
        let session = CaptureReceiptSession(receipt, model: model)
        let id = receipt.captureID
        func current() async throws -> Capture {
            let data = try await VaultRPC.call("agent_read", ["id": id], vault: root)
            return try JSONDecoder().decode(Capture.self, from: data)
        }
        precondition(session.startRename() && session.titleDraft == "Receipt note")
        session.titleDraft = "Uncommitted title"
        session.endRename()
        let canceled = try await current()
        precondition(canceled.title == "Receipt note")
        let renamed = await session.apply(.rename("Renamed receipt note"))
        let renameReadback = try await current()
        precondition(renamed && session.title == "Renamed receipt note" && renameReadback.body == "Original body")
        let reverted = await session.undo()
        precondition(reverted && session.title == "Receipt note")
        let stale = CaptureReceiptSession(receipt, model: model)
        _ = await session.apply(.rename("Newer title"))
        let overwritten = await stale.apply(.rename("Stale title"))
        let conflicts = try await current()
        precondition(!overwritten && conflicts.title == "Newer title")
        let tags = CaptureReceiptSession.Input.parse(" #pencil #paper ", spaces: [])
        precondition(tags == .tags(["pencil", "paper"]))
        let clock = Date()
        let relativeDay = Calendar.current.date(byAdding: .weekOfYear, value: 2, to: clock)!
        precondition(CaptureReceiptSession.Input.parse("in 2 weeks", spaces: [], now: clock) == .reminder(relativeDay))
        var success = await session.apply(tags!)
        precondition(success)
        success = await session.apply(.newSpace("Inspiration"))
        precondition(success && session.destination == "Inspiration")
        var saved = try await current()
        precondition(saved.tags == ["pencil", "paper"] && saved.triage == "archive")

        success = await session.apply(.pin)
        precondition(success && session.isPinned && session.canUndo)
        success = await session.undo()
        precondition(success && !session.isPinned)
        let reminder = Date().addingTimeInterval(3600)
        success = await session.apply(.reminder(reminder))
        saved = try await current()
        precondition(success && saved.triage == "later" && saved.due_at == Int(reminder.timeIntervalSince1970))
        _ = try await VaultRPC.call("update", ["id": id, "body": "Concurrent edit"], vault: root)
        success = await session.undo()
        saved = try await current()
        precondition(!success && saved.body == "Concurrent edit" && saved.triage == "later")

        success = await session.apply(.note("Context for my agent"))
        saved = try await current()
        precondition(success && saved.body == "Concurrent edit" && saved.user_note == "Context for my agent")
        precondition(saved.annotations?.isEmpty == true)
        try await model.saveUserNote("Revised context", prior: saved.user_note, id: id, in: root, library: model.spaceDragLibrary)
        saved = try await current()
        precondition(saved.user_note == "Revised context")
        do {
            try await model.saveUserNote("Stale context", prior: nil, id: id, in: root, library: model.spaceDragLibrary)
            preconditionFailure("The inspector accepted a stale note edit")
        } catch is LibraryFailure {}
        let markdown = try await AgentSelection(vault: root, ids: [id]).markdown([id], question: "")
        precondition(markdown.contains("### Capture note\n\nRevised context") && markdown.contains("Concurrent edit"))
        success = await session.trash()
        precondition(success && session.inTrash && session.canUndo)
        success = await session.undo()
        saved = try await current()
        precondition(success && !saved.trashed)
        let replacement = CaptureReceiptSession(receipt, model: model)
        session.close()
        success = await session.apply(.pin)
        precondition(!success)
        try model.switchVault(directory.appendingPathComponent("Other Receipt Library"))
        await model.saveSampledColor("#FEDCBA", in: root, library: library)
        let colors = try await VaultRPC.call("count", ["kind": "color"], vault: root)
        precondition(String(decoding: colors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "1")
        success = await replacement.apply(.pin)
        saved = try await current()
        precondition(!success && !saved.favorite && (published.last ?? nil) == nil)
        print("Capture receipt passed: same-vault actions, versioned undo, tags, Spaces, reminder, context and Trash.")
    }

    @MainActor
    private static func screenshotReview(in directory: URL, png: URL) async throws {
        let target = directory.appendingPathComponent("Screenshot Vault")
        let other = directory.appendingPathComponent("Other Vault")
        let cancelled = directory.appendingPathComponent("cancelled.png")
        try FileManager.default.copyItem(at: png, to: cancelled)
        let review = MediaCaptureReview(vault: target, destination: "Pinned", screenshot: cancelled)
        precondition(review.files == [cancelled] && review.previews[cancelled] != nil && !review.grouped)
        review.cancel()
        let savedAfterCancel = await review.save()
        precondition(!savedAfterCancel)
        precondition(!FileManager.default.fileExists(atPath: cancelled.path))
        let afterCancel = try await captures(vault: target)
        precondition(afterCancel.isEmpty)

        let retry = directory.appendingPathComponent("retry.png")
        let missing = directory.appendingPathComponent("missing.png")
        try FileManager.default.copyItem(at: png, to: retry)
        try FileManager.default.copyItem(at: png, to: missing)
        let draft = MediaCaptureReview(vault: target, destination: "Pinned", screenshot: retry,
                                       source: URL(string: "https://example.invalid/original")!)
        precondition(draft.sourceText == "https://example.invalid/original")
        draft.sourceText = "file:///tmp/example"
        let invalid = await draft.save()
        precondition(!invalid && draft.files == [retry] && draft.message != nil)
        precondition(FileManager.default.fileExists(atPath: retry.path))
        let afterInvalid = try await captures(vault: target)
        precondition(afterInvalid.isEmpty)
        draft.sourceText = "  https://example.invalid/edited  "
        draft.add([missing])
        try FileManager.default.removeItem(at: missing)
        let first = await draft.save()
        precondition(!first && draft.files == [missing] && draft.message != nil)
        precondition(!FileManager.default.fileExists(atPath: retry.path))
        try FileManager.default.copyItem(at: png, to: missing)
        let second = await draft.save()
        precondition(second && draft.files.isEmpty)
        let saved = try await captures(vault: target)
        let otherCaptures = try await captures(vault: other)
        precondition(saved.count == 2 && saved.allSatisfy { $0.spaces == ["Pinned"] })
        precondition(otherCaptures.isEmpty)
        precondition(saved.first { $0.title == "retry" }?.url == "https://example.invalid/edited")
        precondition(saved.contains { $0.title == "missing" && $0.url == nil })

        let groupedImage = directory.appendingPathComponent("grouped-screenshot.png")
        try FileManager.default.copyItem(at: png, to: groupedImage)
        let group = MediaCaptureReview(vault: target, destination: nil, screenshot: groupedImage,
                                       source: URL(string: "https://example.invalid/grouped")!)
        group.add([png])
        group.grouped = true
        let grouped = await group.save()
        precondition(grouped && !FileManager.default.fileExists(atPath: groupedImage.path))
        let withGroup = try await captures(vault: target)
        let post = withGroup.first { $0.kind == "post" }
        precondition(post?.url == "https://example.invalid/grouped" && post?.attachments?.count == 2)

        let blockedVault = directory.appendingPathComponent("Blocked Vault")
        try Data().write(to: blockedVault)
        let blockedImage = directory.appendingPathComponent("blocked.png")
        try FileManager.default.copyItem(at: png, to: blockedImage)
        let blocked = MediaCaptureReview(vault: blockedVault, destination: nil, screenshot: blockedImage,
                                         source: URL(string: "https://example.invalid/remove")!)
        blocked.sourceText = " "
        let failed = await blocked.save()
        precondition(!failed && blocked.files == [blockedImage])
        precondition(FileManager.default.fileExists(atPath: blockedImage.path))
        try FileManager.default.removeItem(at: blockedVault)
        let recovered = await blocked.save()
        precondition(recovered && !FileManager.default.fileExists(atPath: blockedImage.path))
        let recoveredCaptures = try await captures(vault: blockedVault)
        precondition(recoveredCaptures.count == 1 && recoveredCaptures[0].url == nil)
        print("Screenshot review passed: prefill, cancel, pinned destination, and retry without duplicate saves.")
    }

    @MainActor
    private static func checkLibraryImport(_ directory: URL, png: URL, pdf: URL) async throws {
        let vault = directory.appendingPathComponent("Library Import Vault")
        let model = LibraryModel(vault: vault)
        let image = directory.appendingPathComponent("Café reference.png")
        let text = directory.appendingPathComponent("Original source.txt")
        try FileManager.default.copyItem(at: png, to: image)
        try "Synthetic text attachment".write(to: text, atomically: true, encoding: .utf8)
        await model.importFiles([image, text], filePickerSource: true).value
        await model.importFiles([pdf]).value
        precondition(model.error == nil)

        let imported = try await captures(vault: vault)
        precondition(imported.count == 3)
        for (kind, filename): (String, String?) in [("image", image.lastPathComponent),
                                                     ("text", text.lastPathComponent), ("pdf", nil)] {
            let capture = imported.first { $0.kind == kind }!
            let response = try helperJSON(["capture", "get", capture.id, "--json"], vault: vault)
            verifyFileSource(response, id: capture.id, filename: filename)
        }
        print("Library import preserves picked basenames and leaves unmarked imports without picker provenance.")
    }

    private static func captures(vault: URL) async throws -> [Capture] {
        let data = try await VaultRPC.call("list", [:], vault: vault)
        return try JSONDecoder().decode([Capture].self, from: data)
    }

    private static func helperJSON(_ args: [String], vault: URL, input: Data? = nil) throws -> [String: Any] {
        let process = Process()
        process.executableURL = VaultRPC.helper
        process.arguments = args + ["--vault", vault.path]
        let output = Pipe()
        process.standardOutput = output
        let pipe = Pipe()
        if input != nil { process.standardInput = pipe }
        try process.run()
        if let input {
            try pipe.fileHandleForWriting.write(contentsOf: input)
            try pipe.fileHandleForWriting.close()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    private static func verifyGroupedMatch(_ response: [String: Any], id: String) {
        let data = response["data"] as! [String: Any]
        let hits = data["items"] as! [[String: Any]]
        precondition(hits.count == 1 && hits[0]["matchedField"] as? String == "Content")
        precondition((hits[0]["capture"] as? [String: Any])?["id"] as? String == id)
        let source = (hits[0]["capture"] as! [String: Any])["source"] as? [String: Any]
        precondition(source?["kind"] as? String != "file" && source?["fileName"] == nil)
    }

    private static func verifyFileSource(_ response: [String: Any], id: String, filename: String? = "fixture.png") {
        let data = response["data"] as! [String: Any]
        let items = data["items"] as! [[String: Any]]
        precondition(items.count == 1)
        let capture = items[0]["capture"] as! [String: Any]
        precondition(capture["id"] as? String == id)
        let source = capture["source"] as? [String: Any]
        precondition(source?["fileName"] as? String == filename,
                     "Expected source basename \(filename ?? "none"), found \(source?["fileName"] ?? "none")")
        if filename != nil { precondition(source?["kind"] as? String == "file") }
    }

    @MainActor
    private static func writePDF(_ url: URL) throws {
        let canvas = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        let label = NSTextField(labelWithString: "Synthetic PDF attachment")
        label.frame = canvas.bounds
        canvas.addSubview(label)
        try canvas.dataWithPDF(inside: canvas.bounds).write(to: url)
    }

    @MainActor
    private static func writePNG(_ url: URL) throws {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 32,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: 64, height: 32).fill()
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}
