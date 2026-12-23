import SwiftUI

struct CaptureAITaggingSettings: View {
    @ObservedObject var library: LibraryModel
    @AppStorage(CaptureTaggingProvider.preference) private var saved = Data()
    @State private var preset = CaptureTaggingProvider.Preset.openAI
    @State private var endpoint = ""
    @State private var model = CaptureTaggingProvider.Preset.openAI.defaultModel ?? ""
    @State private var key = ""
    @State private var status: String?
    @State private var failed = false
    @State private var testing = false

    private var selectedProvider: Binding<CaptureTaggingProvider.Preset> {
        Binding(get: { preset }, set: { choice in
            let previous = CaptureTaggingProvider.decode(saved)
            preset = choice
            endpoint = previous?.preset == .custom ? previous?.endpoint.absoluteString ?? "" : ""
            model = (previous?.preset == choice ? previous?.model : choice.defaultModel) ?? ""
            key = ""
            status = nil
        })
    }

    var body: some View {
        Section {
            Group {
                Picker("Provider", selection: selectedProvider) {
                    ForEach(CaptureTaggingProvider.Preset.allCases) { Text($0.usesAgent ? "\($0.rawValue) (ACP)" : $0.rawValue).tag($0) }
                }
                if preset == .custom {
                    TextField("HTTPS endpoint", text: $endpoint, prompt: Text("https://example.com/v1/chat/completions"))
                }
                if !preset.usesAgent {
                    TextField("Vision model", text: $model, prompt: Text(preset.defaultModel ?? "Image-capable model ID"))
                    SecureField(preset == .custom ? "API key (optional)" : "API key", text: $key)
                }
            }
            .disabled(testing)
            Text(preset.usesAgent
                 ? "Uses your \(preset.rawValue) sign-in and its default model, in a separate ACP session without Palette’s library tools. Your agent may retain a record of the request."
                 : "Keys are stored in Keychain. Leave the key blank to reuse a saved key for this endpoint.")
                .font(.caption).foregroundStyle(.secondary)
            if preset.usesAgent, let setup = ACPAgent(rawValue: preset.rawValue)?.resolve().setup {
                Text(setup).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            HStack {
                Button("Save Provider", action: save)
                Button("Test Connection", action: testConnection)
                if CaptureTaggingProvider.decode(saved) != nil {
                    Button("Remove Setup", action: remove)
                }
            }
            .disabled(testing)
            Text("Test Connection sends a generated test image and may incur a provider charge.")
                .font(.caption).foregroundStyle(.secondary)
            if let provider = CaptureTaggingProvider.decode(saved) {
                Text("Saved provider: \(provider.preset.rawValue) · \(provider.model)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let status {
                Text(status).foregroundStyle(failed ? Color.red : Color.secondary)
            }
            Toggle("Automatically tag new captures in this library", isOn: $library.automaticAITaggingEnabled)
                .disabled(CaptureTaggingProvider.decode(saved) == nil && !library.automaticAITaggingEnabled)
            Text("Only new captures without tags send a thumbnail or capture text to the saved provider. Requests may incur provider charges.")
                .font(.caption).foregroundStyle(.secondary)
        } header: {
            Label("Capture tagging provider", systemImage: "tag")
        } footer: {
            Text("In a capture’s Info tab, choose Suggest AI Tags & Style to get suggestions from your saved provider.")
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard let provider = CaptureTaggingProvider.decode(saved) else { return }
        preset = provider.preset
        model = provider.model
        if preset == .custom { endpoint = provider.endpoint.absoluteString }
    }

    private func save() {
        do {
            let provider = try CaptureTaggingProvider(preset: preset, endpoint: endpoint, model: model)
            let configuration = try JSONEncoder().encode(provider)
            let credential = key.trimmingCharacters(in: .whitespacesAndNewlines)
            if !credential.isEmpty {
                try provider.saveKey(credential)
            } else if preset.needsKey, try provider.key() == nil {
                throw AIError("Enter an API key for this provider.")
            }
            saved = configuration
            model = provider.model
            key = ""
            failed = false
            status = "Provider saved."
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }

    private func testConnection() {
        testing = true
        failed = false
        status = "Testing connection…"
        Task {
            defer { testing = false }
            do {
                let provider = try CaptureTaggingProvider(preset: preset, endpoint: endpoint, model: model)
                let entered = key.trimmingCharacters(in: .whitespacesAndNewlines)
                let credential = entered.isEmpty ? try provider.key() : entered
                if provider.preset.usesAgent {
                    let reply = try await provider.styleSuggestions(image: CaptureTaggingImage.connectionTestJPEG(), key: nil)
                    if reply.tags.isEmpty { throw AIError("\(provider.preset.rawValue) returned no tags for the test image.") }
                } else {
                    try await provider.testConnection(key: credential)
                }
                let needsSave = !entered.isEmpty || provider != CaptureTaggingProvider.decode(saved)
                status = "\(provider.preset.rawValue) returned tags for the test image."
                    + (needsSave ? " Click Save Provider to use these settings." : "")
            } catch {
                failed = true
                status = error.localizedDescription
            }
        }
    }

    private func remove() {
        guard let provider = CaptureTaggingProvider.decode(saved) else { return }
        do {
            try provider.removeKey()
            saved = Data()
            library.automaticAITaggingEnabled = false
            key = ""
            failed = false
            status = "Tagging setup removed."
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }
}
