// Run from the repository with swiftc mac/AIProvider.swift tests/ai_provider_fixtures.swift -o <scratch>/ai-fixtures.
import Foundation

@main
struct AIProviderFixtures {
    static func main() async throws {
        let audio = Data([0, 13, 10, 255])
        let voice = try AIProvider.voiceRequest(audio: audio, language: "fr", key: "fixture-key")
        let multipart = voice.httpBody!
        precondition(voice.url?.absoluteString == "https://api.openai.com/v1/audio/transcriptions" && voice.httpMethod == "POST")
        precondition(voice.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-key")
        precondition(voice.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        precondition(multipart.range(of: Data("\r\n\r\ngpt-transcribe\r\n".utf8)) != nil)
        precondition(multipart.range(of: Data("name=\"language\"\r\n\r\nfr\r\n".utf8)) != nil)
        precondition(multipart.range(of: audio) != nil && multipart.range(of: Data("fixture-key".utf8)) == nil)
        let auto = try AIProvider.voiceRequest(audio: audio, language: "en\r\n", key: "fixture-key")
        precondition(auto.httpBody?.range(of: Data("name=\"language\"".utf8)) == nil)
        precondition((try? AIProvider.voiceRequest(audio: Data(), language: nil, key: "fixture-key")) == nil)
        precondition((try? AIProvider.voiceRequest(audio: audio, language: nil, key: "bad\r\nkey")) == nil)
        let files = FileManager.default
        let vault = files.temporaryDirectory.appendingPathComponent("voice-provider-fixture-\(UUID())")
        let managed = vault.appendingPathComponent("files")
        try files.createDirectory(at: managed, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: vault) }
        let recording = managed.appendingPathComponent("recording.m4a")
        try audio.write(to: recording)
        let outside = vault.appendingPathComponent("outside.m4a")
        try audio.write(to: outside)
        let linked = managed.appendingPathComponent("linked.m4a")
        try files.linkItem(at: outside, to: linked)
        let symlink = managed.appendingPathComponent("symlink.m4a")
        try files.createSymbolicLink(at: symlink, withDestinationURL: outside)
        precondition((try? AIProvider.managedVoiceAudio(recording, vault: vault)) == audio)
        for invalid in [linked, outside, symlink] {
            precondition((try? AIProvider.managedVoiceAudio(invalid, vault: vault)) == nil)
        }
        do {
            _ = try await AIProvider.transcribeVoice(outside, vault: vault, language: nil) { throw CancellationError() }
            preconditionFailure("Expected consent check before accessing credentials or the recording")
        } catch is CancellationError {}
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
            let followUp = try provider.request(
                model: "fixture-model", key: provider.requiresKey ? "fixture-key" : nil,
                question: "Continue this discussion", sources: [],
                previousTurns: [AssistantTurn(question: "Earlier question", answer: "Earlier answer")]
            )
            let followUpBody = try JSONSerialization.jsonObject(with: followUp.httpBody!) as! [String: Any]
            let sequence = followUpBody[provider == .gemini ? "contents" : "messages"] as? [[String: Any]]
            let expectedRoles = provider == .gemini ? ["user", "model", "user"] :
                provider == .anthropic ? ["user", "assistant", "user"] : ["system", "user", "assistant", "user"]
            precondition(sequence?.compactMap { $0["role"] as? String } == expectedRoles)
            let followUpText = String(decoding: followUp.httpBody!, as: UTF8.self)
            precondition(followUpText.contains("Earlier question") && followUpText.contains("Earlier answer")
                         && followUpText.contains("Continue this discussion") && !followUpText.contains("Synthetic body"))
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
    }
}
