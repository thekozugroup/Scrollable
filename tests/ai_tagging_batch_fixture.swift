import Foundation
import ImageIO
import SwiftUI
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
        let data: String
        if status != 200 {
            data = #"{"error":{"code":402,"message":"test billing error"}}"#
        } else if excerpt.contains("Empty suggestions fixture") {
            data = #"{"choices":[{"message":{"content":"{\"summary\":null,\"tags\":[]}"}}]}"#
        } else {
            data = #"{"choices":[{"message":{"content":"{\"summary\":\"A muted layout\",\"tags\":[\"Editorial\",\"Muted\"]}"}}]}"#
        }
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
        // The same binary plays the ACP agent and its "mcp list" command.
        if CommandLine.arguments.dropFirst().first == "mcp" {
            print(#"[{"name":"private-server"}]"#)
            return
        }
        if CommandLine.arguments.dropFirst().first == "--agent" { try runAgent(); return }
        try await testAgentTagging()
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
        let descriptionsKey = CaptureTaggingBatch.saveDescriptionsPreference
        let priorDescriptions = UserDefaults.standard.object(forKey: descriptionsKey)
        UserDefaults.standard.removeObject(forKey: descriptionsKey)
        defer { UserDefaults.standard.set(priorDescriptions, forKey: descriptionsKey) }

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
        precondition(library.libraryChangeBlocker != nil)
        do {
            try library.switchVault(vault.appendingPathComponent("Other"))
            preconditionFailure("A library switch interrupted tagging.")
        } catch {
            precondition(library.vault == vault && library.aiTagging.running)
        }
        let first = try await finished()
        precondition(library.libraryChangeBlocker == nil)
        precondition(first.total == 1 && first.tagged == 1 && first.described == 0 && first.failed == 0)
        let beforeOptIn = try await read(picture.id)
        precondition(beforeOptIn.description == nil)
        let untouched = try await read(note.id)
        precondition(untouched.tags == ["Existing"] && untouched.user_note == "Private rationale")
        let empty = try await CaptureTaggingPlan.prepare(selection: nil, mode: .untagged, vault: vault)
        precondition(empty.ids.isEmpty)
        // Reuse an old confirmation after the image has gained tags.
        library.aiTagging.start(untagged, in: library)
        let stale = try await finished()
        precondition(stale.skipped == 1 && stale.tagged == 0)
        precondition(TaggingResponse.responses.withLock { TaggingResponse.requests.count } == 1)

        _ = try await VaultRPC.call("agent_update",
            ["id": note.id, "description": "Original description"], vault: vault)
        UserDefaults.standard.set(true, forKey: descriptionsKey)
        let all = try await CaptureTaggingPlan.prepare(selection: nil, mode: .all, vault: vault)
        precondition(Set(all.ids) == [note.id, picture.id])
        library.aiTagging.start(all, in: library)
        let retag = try await finished()
        precondition(retag.completed == 2 && retag.tagged == 1 && retag.described == 1 && retag.failed == 0)
        let readNote = try await read(note.id), readImage = try await read(picture.id)
        precondition(Set(readNote.tags) == ["Existing", "Editorial", "Muted"])
        precondition(readNote.user_note == "Private rationale" && Set(readImage.tags) == ["Editorial", "Muted"])
        precondition(readNote.description == "Original description" && readImage.description == "A muted layout")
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
        try await checkReaderSize(library, image: picture.id)
        TaggingResponse.responses.withLock { TaggingResponse.status = 200 }

        precondition(!library.automaticAITaggingEnabled)
        library.automaticAITaggingEnabled = true
        defer { library.automaticAITaggingEnabled = false }
        _ = try await library.saveNewCapture(["kind": "note", "title": "Text fixture auto", "body": "Muted typography"])
        let automatic = try await finished()
        precondition(automatic.automatic && automatic.tagged == 1 && automatic.described == 1)
        let allAfterAutomatic = try await CaptureTaggingPlan.prepare(selection: nil, mode: .all, vault: vault)
        let automaticIDs = Set(allAfterAutomatic.ids).subtracting([note.id, picture.id])
        precondition(automaticIDs.count == 1)
        let automaticCapture = try await read(automaticIDs.first!)
        precondition(automaticCapture.description == "A muted layout" && automaticCapture.user_note == nil)
        let other = LibraryModel(vault: root.appendingPathComponent("Another Vault"))
        precondition(!other.automaticAITaggingEnabled)
        library.aiTagging.enqueue([note.id, note.id], in: library)
        let repeatTags = try await finished()
        precondition(repeatTags.total == 1 && repeatTags.skipped == 1)
        precondition(TaggingResponse.responses.withLock { TaggingResponse.requests.count } == 5)
        let blank = try await capture(["kind": "note", "title": "Empty suggestions fixture", "body": "Fixture"])
        let beforeEmpty = try await read(blank.id)
        let emptySuggestions = try await CaptureTaggingPlan.prepare(selection: [blank.id], mode: .all, vault: vault)
        library.aiTagging.start(emptySuggestions, in: library)
        let noChanges = try await finished()
        precondition(noChanges.skipped == 1 && noChanges.updated == 0 && noChanges.failed == 0)
        let afterEmpty = try await read(blank.id)
        precondition(afterEmpty.description == nil && afterEmpty.tags.isEmpty && afterEmpty.version == beforeEmpty.version)
        print("Batch tagging, automatic tagging, and opt-in description saving passed.")
    }

    // Measuring a progress label at zero width must not force a compact window taller.
    @MainActor
    static func checkReaderSize(_ library: LibraryModel, image: String) async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let bounds = CGRect(x: 0, y: 0, width: 760, height: 500)
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        let host = NSHostingView(rootView: LibraryView(model: library).environmentObject(library))
        host.frame = bounds
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        library.incomingID = image
        for _ in 0..<100 where library.incomingID != nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        host.layoutSubtreeIfNeeded()
        precondition(library.incomingID == nil && library.error == nil && library.aiTagging.progress != nil)
        precondition(!panel.isVisible && !panel.isKeyWindow && host.bounds.size == bounds.size)
    }

    @MainActor
    static func testAgentTagging() async throws {
        let binary = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path
        for (preset, agent) in [(CaptureTaggingProvider.Preset.codex, ACPAgent.codex), (.claudeCode, .claude)] {
            let provider = try CaptureTaggingProvider(preset: preset, endpoint: "", model: "")
            precondition(preset.rawValue == agent.rawValue && !preset.needsKey)
            let stored = try JSONEncoder().encode(provider), key = try provider.key()
            precondition(CaptureTaggingProvider.decode(stored) == provider && key == nil)
            let configuration = ACPConfiguration(executable: binary, arguments: ["--agent", agent.rawValue],
                                                 agent: agent, cli: binary)
            let image = try await provider.styleSuggestions(image: CaptureTaggingImage.connectionTestJPEG(), key: nil,
                                                            configuration: configuration)
            precondition(image.tags == ["Editorial", "Muted"] && image.description == "A muted layout")
            let text = try await provider.styleSuggestions(text: "Synthetic excerpt", key: nil, configuration: configuration)
            precondition(text.tags == image.tags)
        }
        let codex = try CaptureTaggingProvider(preset: .codex, endpoint: "", model: "")
        for configuration in [
            // A session that isn't read-only and an agent that can't be restricted must not be prompted.
            ACPConfiguration(executable: binary, arguments: ["--agent", "writable"], agent: .codex, cli: binary),
            ACPConfiguration(executable: binary, arguments: ["--agent", "unused"], agent: .gemini)
        ] {
            do {
                _ = try await codex.styleSuggestions(text: "Synthetic excerpt", key: nil, configuration: configuration)
                preconditionFailure("An unrestricted agent must not be used")
            } catch let failure as CaptureTaggingFailure {
                precondition(failure.shouldStopBatch)
            }
        }
        print("ACP tagging: isolated Codex and Claude Code sessions, image and text input, and refusals passed.")
    }

    static func runAgent() throws {
        typealias JSON = [String: Any]
        let kind = CommandLine.arguments[2]
        func emit(_ object: JSON) throws {
            var value = object
            value["jsonrpc"] = "2.0"
            try FileHandle.standardOutput.write(contentsOf: JSONSerialization.data(withJSONObject: value) + Data([10]))
        }
        func packet() throws -> JSON? {
            guard let line = readLine() else { return nil }
            return try JSONSerialization.jsonObject(with: Data(line.utf8)) as? JSON
        }
        while let message = try packet() {
            let params = message["params"] as? JSON ?? [:]
            let id = message["id"] as? Int ?? 0
            switch message["method"] as? String {
            case "initialize":
                precondition((params["clientCapabilities"] as? JSON)?.isEmpty == true)
                try emit(["id": id, "result": ["protocolVersion": 1, "agentCapabilities":
                    ["promptCapabilities": ["image": true, "embeddedContext": true]]]])
            case "session/new":
                precondition((params["mcpServers"] as? [JSON])?.isEmpty == true)
                let instruction: String?
                if kind == "Claude Code" {
                    let meta = params["_meta"] as! JSON
                    let options = (meta["claudeCode"] as! JSON)["options"] as! JSON
                    precondition((options["tools"] as? [String])?.isEmpty == true)
                    precondition((options["settingSources"] as? [String])?.isEmpty == true)
                    precondition(options["strictMcpConfig"] as? Bool == true)
                    instruction = meta["systemPrompt"] as? String
                } else {
                    let environment = ProcessInfo.processInfo.environment
                    let config = try JSONSerialization.jsonObject(with: Data(environment["CODEX_CONFIG"]!.utf8)) as! JSON
                    precondition(environment["INITIAL_AGENT_MODE"] == "read-only")
                    precondition((config["features"] as? [String: Bool])?["shell_tool"] == false)
                    precondition((config["mcp_servers"] as? [String: [String: Bool]])?["private-server"]?["enabled"] == false)
                    instruction = config["developer_instructions"] as? String
                }
                precondition(instruction == CaptureTaggingProvider.instruction)
                try emit(["id": id, "result": ["sessionId": "tag",
                    "modes": ["currentModeId": kind == "writable" ? "agent" : "read-only"]]])
            case "session/prompt":
                precondition(kind == "Codex" || kind == "Claude Code")
                let blocks = params["prompt"] as! [JSON]
                // Text blocks would start the Codex adapter's unrestricted title thread.
                precondition(blocks.count == 1 && ["image", "resource"].contains(blocks[0]["type"] as! String))
                if blocks[0]["type"] as? String == "resource" {
                    let resource = blocks[0]["resource"] as! [String: String]
                    precondition(resource == ["uri": "capture://excerpt", "mimeType": "text/plain", "text": "Synthetic excerpt"])
                }
                try emit(["id": "ask", "method": "session/request_permission", "params": ["sessionId": "tag"]])
                let permission = try packet()!
                precondition(((permission["result"] as? JSON)?["outcome"] as? JSON)?["outcome"] as? String == "cancelled")
                try emit(["id": "read", "method": "fs/read_text_file", "params": ["sessionId": "tag"]])
                let refusal = try packet()!
                precondition(refusal["error"] != nil)
                for chunk in ["Here are the tags: ", #"{"summary":"A muted layout","#, #""tags":["Editorial","Muted"]}"#] {
                    try emit(["method": "session/update", "params": ["sessionId": "tag", "update":
                        ["sessionUpdate": "agent_message_chunk", "content": ["type": "text", "text": chunk]]]])
                }
                try emit(["id": id, "result": ["stopReason": "end_turn"]])
            default: fatalError("Unexpected request")
            }
        }
    }
}
