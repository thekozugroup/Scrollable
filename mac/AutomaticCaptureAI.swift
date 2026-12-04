import Foundation

struct AutomaticCaptureAI: Codable, Equatable {
    static let preference = "capture.automaticAIProvider"
    let provider: AIProvider
    let model: String

    static func active(in defaults: UserDefaults = .standard) -> Self? {
        guard let provider = AIProvider(rawValue: defaults.string(forKey: "assistant.provider") ?? AIProvider.openAI.rawValue),
              let model = defaults.string(forKey: "assistant.model")?.trimmingCharacters(in: .whitespacesAndNewlines),
              (try? provider.validateModel(model)) != nil else { return nil }
        return Self(provider: provider, model: model)
    }

    static func approved(in defaults: UserDefaults = .standard) -> Self? {
        guard defaults.bool(forKey: CaptureAIActionView.enabledPreference),
              let active = active(in: defaults),
              let data = defaults.data(forKey: preference),
              (try? JSONDecoder().decode(Self.self, from: data)) == active else { return nil }
        return active
    }
}

struct CaptureAIReview: Decodable {
    let id: String
    let stale: Bool
    let suggestions: CaptureAISuggestions

    func apply(_ fields: [String], keyword: String? = nil, spaces: [String]? = nil, to captureID: String, in vault: URL) async throws -> Self? {
        var arguments: [String: Any] = ["id": captureID, "review_id": id, "fields": fields]
        arguments["keyword"] = keyword
        arguments["spaces"] = spaces
        let data = try await VaultRPC.call("apply_ai_review", arguments, vault: vault)
        return try JSONDecoder().decode(Self?.self, from: data)
    }
}

struct CaptureAIReviewState: Decodable {
    let version: Int
    let same_source: Bool
    let review: CaptureAIReview?

    static func read(_ item: Capture, vault: URL) async throws -> Self {
        let data = try await VaultRPC.call("ai_review", ["id": item.id, "title": item.title, "body": item.body], vault: vault)
        return try JSONDecoder().decode(Self.self, from: data)
    }

    @MainActor
    static func generate(_ request: CaptureAIRequest, provider: AIProvider, model: String, captureID: String,
                         version: Int, vault: URL, isCurrent: () -> Bool) async throws -> CaptureAIReview? {
        guard isCurrent() else { return nil }
        try Task.checkCancellation()
        let text = try await provider.send(model: model, question: request.question, sources: [request.source],
                                           instruction: request.instructions)
        try Task.checkCancellation()
        guard isCurrent() else { return nil }
        let suggestions = try CaptureAISuggestions.parse(text, spaces: request.spaces)
        let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(suggestions))
        let data = try await VaultRPC.call("save_ai_review", ["id": captureID, "if_version": version,
                                                             "suggestions": payload], vault: vault)
        return try JSONDecoder().decode(CaptureAIReview.self, from: data)
    }
}
