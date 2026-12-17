import Foundation
import ImageIO
import UniformTypeIdentifiers

private final class TaggingResponse: URLProtocol {
    static let responses = NSLock()
    nonisolated(unsafe) static var requests: [(image: Bool, text: Bool, privateNote: Bool)] = []
    nonisolated(unsafe) static var status = 200

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var payload = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                precondition(count >= 0)
                if count == 0 { break }
                payload.append(contentsOf: buffer.prefix(count))
            }
        }
        let json = try! JSONSerialization.jsonObject(with: payload) as! [String: Any]
        let messages = json["messages"] as! [[String: Any]]
        let content = messages.last?["content"]
        let parts = content as? [[String: Any]] ?? []
        let excerpt = content as? String ?? parts.compactMap { $0["text"] as? String }.joined(separator: " ")
        let hasJPEG = parts.contains { part in
            (part["image_url"] as? [String: String])?["url"]?.hasPrefix("data:image/jpeg;base64,") == true
        }
        let status = Self.responses.withLock {
            Self.requests.append((hasJPEG, excerpt.contains("Text fixture"), excerpt.contains("Private rationale")))
            return Self.status
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        let data = status == 200
            ? #"{"choices":[{"message":{"content":"{\"summary\":\"A muted layout\",\"tags\":[\"Editorial\",\"Muted\"]}"}}]}"#
            : #"{"error":{"code":402,"message":"test billing error"}}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(data.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@main
struct TaggingBatchFixture {
    @MainActor
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let scratch = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let vault = scratch.appendingPathComponent("AI Tagging Vault")
        let image = scratch.appendingPathComponent("sample.png")
        let canvas = CGContext(data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        canvas.setFillColor(red: 0.2, green: 0.45, blue: 0.7, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: 48, height: 48))
        let encoder = CGImageDestinationCreateWithURL(image as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(encoder, canvas.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(encoder))
        let library = LibraryModel(vault: vault)
        let provider = try CaptureTaggingProvider(preset: .custom,
            endpoint: "https://scrollable-fixture.invalid/v1/chat/completions", model: "fixture")
        UserDefaults.standard.set(try JSONEncoder().encode(provider), forKey: CaptureTaggingProvider.preference)
        defer { UserDefaults.standard.removeObject(forKey: CaptureTaggingProvider.preference) }
        library.aiTagging.providerProtocolClasses = [TaggingResponse.self]

        func capture(_ fields: [String: Any]) async throws -> Capture {
            try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("save", fields, vault: vault))
        }
        func read(_ id: String) async throws -> Capture {
            try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("agent_read", ["id": id], vault: vault))
        }
        func finished() async throws -> CaptureTaggingBatch.Progress {
            for _ in 0..<300 where library.aiTagging.running { try await Task.sleep(for: .milliseconds(30)) }
            guard !library.aiTagging.running, let progress = library.aiTagging.progress else { throw CocoaError(.fileReadUnknown) }
            return progress
        }

        let note = try await capture(["kind": "note", "title": "Text fixture", "body": "Magazine layout", "tags": ["Existing"]])
        let savedNote = try await read(note.id)
        _ = try await VaultRPC.call("receipt_update",
            ["id": note.id, "if_version": savedNote.version!, "user_note": "Private rationale"], vault: vault)
        let picture = try await capture(["kind": "image", "title": "Image fixture", "file": image.path])
        let untagged = try await CaptureTaggingPlan.prepare(selection: nil, mode: .untagged, vault: vault)
        precondition(untagged.ids == [picture.id])
        let selection = [note.id, picture.id, picture.id]
        let selected = try await CaptureTaggingPlan.prepare(selection: selection, mode: .untagged, vault: vault)
        precondition(selected.ids == [picture.id])
        library.aiTagging.start(selected, in: library)
        let first = try await finished()
        precondition(first.total == 1 && first.tagged == 1 && first.failed == 0)
        let untouched = try await read(note.id)
        precondition(untouched.tags == ["Existing"] && untouched.user_note == "Private rationale")
        let empty = try await CaptureTaggingPlan.prepare(selection: nil, mode: .untagged, vault: vault)
        precondition(empty.ids.isEmpty)
        // Reuse an old confirmation after the image has gained tags.
        library.aiTagging.start(untagged, in: library)
        let stale = try await finished()
        precondition(stale.skipped == 1 && stale.tagged == 0)
        precondition(TaggingResponse.responses.withLock { TaggingResponse.requests.count } == 1)

        let all = try await CaptureTaggingPlan.prepare(selection: nil, mode: .all, vault: vault)
        precondition(Set(all.ids) == [note.id, picture.id])
        library.aiTagging.start(all, in: library)
        let retag = try await finished()
        precondition(retag.total == 2 && retag.tagged == 1 && retag.skipped == 1 && retag.failed == 0)
        let readNote = try await read(note.id), readImage = try await read(picture.id)
        precondition(Set(readNote.tags) == ["Existing", "Editorial", "Muted"])
        precondition(readNote.user_note == "Private rationale" && Set(readImage.tags) == ["Editorial", "Muted"])
        let requests = TaggingResponse.responses.withLock { TaggingResponse.requests }
        precondition(requests.count == 3 && requests.filter(\.image).count == 2 && requests.contains(where: \.text))
        precondition(!requests.contains(where: \.privateNote))

        TaggingResponse.responses.withLock { TaggingResponse.status = 402 }
        let allSelected = try await CaptureTaggingPlan.prepare(selection: selection, mode: .all, vault: vault)
        precondition(allSelected.ids == [note.id, picture.id])
        library.aiTagging.start(allSelected, in: library)
        let failure = try await finished()
        precondition(failure.total == 2 && failure.failed == 1 && failure.completed == 1)
        precondition(failure.failure?.contains("billing") == true)
        TaggingResponse.responses.withLock { TaggingResponse.status = 200 }

        precondition(!library.automaticAITaggingEnabled)
        library.automaticAITaggingEnabled = true
        defer { library.automaticAITaggingEnabled = false }
        _ = try await library.saveNewCapture(["kind": "note", "title": "Text fixture auto", "body": "Muted typography"])
        let automatic = try await finished()
        precondition(automatic.automatic && automatic.tagged == 1)
        let other = LibraryModel(vault: root.appendingPathComponent("Another Vault"))
        precondition(!other.automaticAITaggingEnabled)
        library.aiTagging.enqueue([note.id, note.id], in: library)
        let repeatTags = try await finished()
        precondition(repeatTags.total == 1 && repeatTags.skipped == 1)
        precondition(TaggingResponse.responses.withLock { TaggingResponse.requests.count } == 5)
        print("Untagged and retag modes, selection, stale eligibility, billing stop and automatic tagging passed.")
    }
}
