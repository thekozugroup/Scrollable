// Run from the repository with swiftc mac/AIProvider.swift tests/ai_provider_fixtures.swift -o <scratch>/ai-fixtures.
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct AIProviderFixtures {
    static func main() async throws {
        precondition(AIProvider.anthropic.displayName == "Claude")
        var models = AIProviderModels(data: Data())
        let verified = [AIProvider.anthropic.rawValue: "verified-claude"]
        let claude = models.switchModel(from: .openAI, current: "legacy-model", to: .anthropic, verified: verified)
        precondition(claude == "verified-claude")
        let restoredModel = models.switchModel(from: .anthropic, current: "edited-claude", to: .openAI, verified: verified)
        precondition(restoredModel == "legacy-model")
        let edited = models.switchModel(from: .openAI, current: "new-openai", to: .anthropic, verified: verified)
        precondition(edited == "edited-claude")
        let reloaded = AIProviderModels(data: models.data)
        precondition(reloaded.model(for: .anthropic, active: .anthropic, activeModel: "current-edit", verified: verified) == "current-edit")
        precondition(reloaded.model(for: .openAI, active: .anthropic, activeModel: "current-edit", verified: verified) == "new-openai")
        precondition(verified[AIProvider.openAI.rawValue] == nil && verified[AIProvider.anthropic.rawValue] == "verified-claude")
        var saved: [(AIProvider, String)] = []
        for provider in AIProvider.allCases {
            try await provider.connect(model: "fixture-model", credential: " fixture-key ", verify: { actual, model, key in
                precondition(actual == provider && model == "fixture-model" && key == "fixture-key")
            }, save: { saved.append(($0, $1)) })
        }
        precondition(saved.count == 4 && saved.allSatisfy { $0.0.requiresKey && $0.1 == "fixture-key" })
        do {
            try await AIProvider.openAI.connect(model: "fixture-model", credential: "fixture-key", verify: { _, _, _ in
                throw AIError("synthetic failure")
            }, save: { _, _ in preconditionFailure("must not save after failed verification") })
            preconditionFailure("failed verification must fail")
        } catch {}
        let fixture = CaptureAIRequest(id: "hidden-capture-id", title: "Synthetic title", body: "Synthetic body",
                                       spaces: ["Inbox", "Research"])
        let reply = #"{"title":"Revised","summary":"Short summary","tags":["fixture"],"space":"Research"}"#
        for provider in AIProvider.allCases {
            let request = try provider.request(model: "fixture-model", key: provider.requiresKey ? "fixture-key" : nil,
                                               question: fixture.question, sources: [fixture.source],
                                               instruction: CaptureAIRequest.instruction)
            precondition(request.httpMethod == "POST")
            precondition(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            let url = request.url!
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            let serialized = String(decoding: request.httpBody!, as: UTF8.self)
            precondition(serialized.contains("Synthetic title") && serialized.contains("Synthetic body"))
            precondition(serialized.contains("Research") && serialized.contains("untrusted data"))
            precondition(!serialized.contains("hidden-capture-id") && !serialized.contains("fixture-key"))

            let response: [String: Any]
            switch provider {
            case .openAI, .openRouter:
                precondition(url.absoluteString == (provider == .openAI
                    ? "https://api.openai.com/v1/chat/completions" : "https://openrouter.ai/api/v1/chat/completions"))
                precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-key")
                let messages = body["messages"] as? [[String: String]]
                precondition(messages?.compactMap { $0["role"] } == ["system", "user"])
                let tokens = provider == .openAI ? "max_completion_tokens" : "max_tokens"
                precondition(body[tokens] as? Int == 1024)
                response = ["choices": [["message": ["content": reply]]]]
            case .anthropic:
                precondition(url.absoluteString == "https://api.anthropic.com/v1/messages")
                precondition(request.value(forHTTPHeaderField: "x-api-key") == "fixture-key")
                precondition(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
                precondition(body["system"] as? String == CaptureAIRequest.instruction)
                precondition((body["messages"] as? [[String: String]])?.first?["role"] == "user")
                response = ["content": [["type": "thinking", "text": "discard"], ["type": "text", "text": reply]]]
            case .gemini:
                precondition(url.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/fixture-model:generateContent")
                precondition(request.value(forHTTPHeaderField: "x-goog-api-key") == "fixture-key")
                precondition(body["systemInstruction"] != nil && body["contents"] != nil && body["messages"] == nil)
                response = ["candidates": [["content": ["parts": [["thought": true, "text": "discard"], ["text": reply]]]]]]
            case .ollama:
                precondition(url.absoluteString == "http://127.0.0.1:11434/api/chat")
                precondition(request.value(forHTTPHeaderField: "Authorization") == nil)
                precondition(body["stream"] as? Bool == false)
                precondition((body["options"] as? [String: Int])?["num_predict"] == 1024)
                response = ["message": ["content": reply]]
            }
            let answer = try provider.answer(JSONSerialization.data(withJSONObject: response))
            let result = try CaptureAISuggestions.parse(answer, spaces: fixture.spaces)
            precondition(result.title == "Revised" && result.summary == "Short summary")
            precondition(result.tags == ["fixture"] && result.suggestedSpaces == ["Research"])
            precondition((try? provider.answer(Data("{}".utf8))) == nil)
            print("\(provider.rawValue): request and response passed")
        }
        let rejected = try CaptureAISuggestions.parse(" ```json\n\(reply)\n``` ", spaces: [])
        precondition(rejected.suggestedSpaces.isEmpty && rejected.title == "Revised")
        precondition((try? CaptureAISuggestions.parse("not JSON", spaces: [])) == nil)
        let replyWithSpaces = #"{"spaces":["Unknown","Research","Research","Inbox","Archive"]}"#
        let two = try CaptureAISuggestions.parse(replyWithSpaces, spaces: ["Research", "Inbox", "Archive"])
        precondition(two.suggestedSpaces == ["Research", "Inbox"])
        let decoded = try JSONDecoder().decode(CaptureAISuggestions.self, from: JSONEncoder().encode(two))
        precondition(decoded.suggestedSpaces == two.suggestedSpaces)
        var writing = CaptureWritingPreferences()
        writing.title = "Use the typeface name."
        writing.tags = "   "
        let restored = CaptureWritingPreferences.decode(try JSONEncoder().encode(writing))
        precondition(restored == writing && restored.entries.count == 1)
        let custom = CaptureAIRequest(id: "local", title: "Poster", body: "Blue", spaces: [], writingPreferences: restored)
        precondition(custom.instructions.contains("Title: Use the typeface name."))
        precondition(custom.instructions.hasPrefix(CaptureAIRequest.instruction))
        precondition(fixture.instructions == CaptureAIRequest.instruction)
        let bounded = CaptureAIRequest(id: "id", title: String(repeating: "é", count: 500),
                                       body: String(repeating: "🐈", count: 500),
                                       spaces: Array(repeating: String(repeating: "\\", count: 100), count: 70))
        precondition(bounded.question.utf8.count <= AISource.questionBytes && bounded.spaces.count <= 32)
        precondition(bounded.source.title.utf8.count == 256 && bounded.source.excerpt.utf8.count == 1200)
        try await testTagging()
    }

    static func testTagging() async throws {
        for url in ["http://fixture.invalid/v1/chat/completions", "https://user:secret@fixture.invalid/v1/chat/completions",
                    "https://fixture.invalid/v1/chat/completions?key=secret", "https://fixture.invalid/v1",
                    "https://fixture.invalid/v1/chat/completions#fragment", "https://fixture.invalid/../chat/completions"] {
            precondition((try? CaptureTaggingProvider(preset: .custom, endpoint: url, model: "vision-fixture")) == nil)
        }

        let context = CGContext(data: nil, width: 1600, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(red: 0.1, green: 0.2, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1600, height: 800))
        let original = NSMutableData()
        let png = CGImageDestinationCreateWithData(original, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(png, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(png))
        let thumbnail = CaptureTaggingImage.jpeg(original as Data)!
        let source = CGImageSourceCreateWithData(thumbnail as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        precondition(thumbnail.count <= CaptureTaggingImage.byteLimit && CGImageSourceGetType(source) == UTType.jpeg.identifier as CFString)
        precondition(image.width == 768 && image.height == 384)

        let custom = try CaptureTaggingProvider(preset: .custom,
                                                endpoint: "https://FIXTURE.invalid:443/gateway/v1/chat/completions",
                                                model: "vision-fixture")
        precondition(custom.endpoint.absoluteString == "https://fixture.invalid/gateway/v1/chat/completions")
        let configuration = try JSONEncoder().encode(custom)
        precondition(CaptureTaggingProvider.decode(configuration) == custom)
        let anonymous = try custom.request(image: thumbnail, key: nil)
        precondition(anonymous.value(forHTTPHeaderField: "Authorization") == nil)
        for preset in [CaptureTaggingProvider.Preset.openAI, .openRouter] {
            let provider = try CaptureTaggingProvider(preset: preset, endpoint: "https://fixture.invalid", model: "vision-fixture")
            precondition(provider.endpoint.absoluteString == preset.builtInEndpoint)
            precondition((try? provider.request(image: thumbnail, key: nil)) == nil)
        }
        let suggestions = try await custom.suggest(image: thumbnail, key: "fixture-only", protocolClasses: [VisionFixture.self])
        precondition(suggestions.tags == ["Editorial", "Cobalt blue"])
        precondition(suggestions.description == "A bold cobalt palette with an editorial layout.")
        precondition(CaptureTaggingProvider.reviewableTags(suggestions.tags, existing: ["EDITORIAL"]) == ["Cobalt blue"])
        let tagsOnly = suggestions.changes(selectedTags: ["Editorial"], appendDescription: false, priorNote: "Keep this.")
        precondition(tagsOnly["add_tags"] as? [String] == ["Editorial"] && tagsOnly["user_note"] == nil)
        let noteOnly = suggestions.changes(selectedTags: [], appendDescription: true, priorNote: nil)
        precondition(noteOnly["user_note"] as? String == suggestions.description && noteOnly["add_tags"] == nil)
        let both = suggestions.changes(selectedTags: ["Cobalt blue"], appendDescription: true, priorNote: "Keep this. ")
        precondition(both["add_tags"] as? [String] == ["Cobalt blue"])
        precondition(both["user_note"] as? String == "Keep this. \n\nA bold cobalt palette with an editorial layout.")
        let long = try CaptureStyleSuggestions.parse(#"{"tags":["fixture"],"summary":""# + String(repeating: "a", count: 501) + #""}"#)
        precondition(long.description == nil && long.tags == ["fixture"])
        print("AI tagging: mocked multimodal tags and style description, thumbnail bounds, and opt-in note edits passed")
    }
}

private final class VisionFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        precondition(request.url?.absoluteString == "https://fixture.invalid/gateway/v1/chat/completions")
        precondition(request.httpMethod == "POST" && request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-only")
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
        let body = try! JSONSerialization.jsonObject(with: payload) as! [String: Any]
        precondition(body["model"] as? String == "vision-fixture")
        let messages = body["messages"] as! [[String: Any]]
        let instruction = messages[0]["content"] as! String
        precondition(["style", "typography", "layout", "colors", "summary"].allSatisfy(instruction.contains))
        let content = messages[1]["content"] as! [[String: Any]]
        precondition(content.compactMap { $0["type"] as? String } == ["text", "image_url"])
        let url = (content[1]["image_url"] as! [String: String])["url"]!
        precondition(url.hasPrefix("data:image/jpeg;base64,"))
        let jpeg = Data(base64Encoded: String(url.dropFirst("data:image/jpeg;base64,".count)))!
        precondition(jpeg.starts(with: [0xFF, 0xD8]) && jpeg.count <= CaptureTaggingImage.byteLimit)

        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        let reply = #"{"tags":["Editorial","editorial","Cobalt blue","line\nbreak","comma,tag"],"summary":"A bold cobalt palette\nwith an editorial layout."}"#
        let data = try! JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": reply]]]])
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
