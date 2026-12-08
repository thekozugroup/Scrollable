import SwiftUI

struct CaptureAITaggingSettings: View {
    @AppStorage(CaptureTaggingProvider.preference) private var saved = Data()
    @State private var preset = CaptureTaggingProvider.Preset.openAI
    @State private var endpoint = ""
    @State private var model = ""
    @State private var key = ""
    @State private var status: String?
    @State private var failed = false

    var body: some View {
        Section {
            Picker("Provider", selection: $preset) {
                ForEach(CaptureTaggingProvider.Preset.allCases) { Text($0.rawValue).tag($0) }
            }
            if preset == .custom {
                TextField("HTTPS endpoint", text: $endpoint, prompt: Text("https://example.com/v1/chat/completions"))
            }
            TextField("Vision model", text: $model, prompt: Text(preset.modelPlaceholder))
            SecureField(preset == .custom ? "API key (optional)" : "API key", text: $key)
            Text("Keys are stored in Keychain. Leave the key blank to reuse a saved key for this endpoint.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Save Provider", action: save)
                    .disabled(model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if CaptureTaggingProvider.decode(saved) != nil {
                    Button("Remove Setup", action: remove)
                }
            }
            if let provider = CaptureTaggingProvider.decode(saved) {
                Text("Saved provider: \(provider.preset.rawValue) · \(provider.model)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let status {
                Text(status).foregroundStyle(failed ? Color.red : Color.secondary)
            }
        } header: {
            Text("AI tagging")
        } footer: {
            Text("In a capture’s Info tab, choose Suggest AI Tags & Style to send one thumbnail to your provider.")
        }
        .onAppear(perform: load)
        .onChange(of: preset) {
            key = ""
            status = nil
            let previous = CaptureTaggingProvider.decode(saved)
            model = previous?.preset == preset ? previous?.model ?? "" : ""
        }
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
            } else if preset != .custom, try provider.key() == nil {
                throw AIError("Enter an API key for this provider.")
            }
            saved = configuration
            key = ""
            failed = false
            status = "Provider saved."
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }

    private func remove() {
        guard let provider = CaptureTaggingProvider.decode(saved) else { return }
        do {
            try provider.removeKey()
            saved = Data()
            key = ""
            failed = false
            status = "Tagging setup removed."
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }
}
