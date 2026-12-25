import SwiftUI

struct CaptureAITaggingSettings: View {
    @ObservedObject var library: LibraryModel
    @AppStorage(CaptureTaggingProvider.preference) private var saved = Data()
    @AppStorage(CaptureTaggingBatch.saveDescriptionsPreference) private var saveDescriptions = false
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

    @State private var confirmRemove = false

    var body: some View {
        let configuration = CaptureTaggingProvider.decode(saved)
        let guidance = preset.usesAgent
            ? "Uses your \(preset.rawValue) sign-in in a separate ACP session without library tools. The agent may retain requests."
            : "Keys stay in Keychain. Leave the key blank to reuse a saved key for this endpoint."
        VStack(alignment: .leading, spacing: 22) {
            SettingsPanel(title: "Tagging provider", icon: "key", detail: guidance + " Testing sends a sample image and may incur a charge.") {
                HStack {
                    Text("Provider")
                    Spacer()
                    Picker("Provider", selection: selectedProvider) {
                        ForEach(CaptureTaggingProvider.Preset.allCases) { option in
                            Text(option.usesAgent ? "\(option.rawValue) (ACP)" : option.rawValue).tag(option)
                        }
                    }.labelsHidden().fixedSize()
                }.frame(minHeight: 42)
                if preset == .custom {
                    Divider()
                    HStack {
                        Text("Endpoint")
                        TextField("Endpoint", text: $endpoint, prompt: Text("https://…"))
                            .labelsHidden().multilineTextAlignment(.trailing)
                    }.frame(minHeight: 42)
                }
                if !preset.usesAgent {
                    Divider()
                    HStack {
                        Text("Model")
                        TextField("Model", text: $model, prompt: Text(preset.defaultModel ?? "Vision model ID"))
                            .labelsHidden().multilineTextAlignment(.trailing)
                    }.frame(minHeight: 42)
                    Divider()
                    HStack {
                        Text(preset == .custom ? "API key (optional)" : "API key").fixedSize()
                        SecureField("API key", text: $key, prompt: Text("Enter key"))
                            .labelsHidden().multilineTextAlignment(.trailing)
                    }.frame(minHeight: 42)
                } else if let setup = ACPAgent(rawValue: preset.rawValue)?.resolve().setup {
                    Divider()
                    Text(setup).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
                }
                Divider()
                HStack {
                    if let configuration {
                        Button("Remove…", role: .destructive) { confirmRemove = true }
                            .help("Remove the saved setup for \(configuration.preset.rawValue)")
                    }
                    Spacer(minLength: 4)
                    Button("Test Connection", action: testConnection)
                    Button("Save Provider", action: save).buttonStyle(.borderedProminent)
                }.frame(minHeight: 46)
                if let status {
                    Text(status).foregroundStyle(failed ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                } else if let configuration {
                    Text("Saved · \(configuration.preset.rawValue) · \(configuration.model)")
                        .lineLimit(2).truncationMode(.middle).foregroundStyle(.secondary).padding(.bottom, 8)
                }
            }
            .textFieldStyle(.plain)
            .disabled(testing)
            .alert("Remove the saved tagging provider?", isPresented: $confirmRemove) {
                Button("Cancel", role: .cancel) {}
                Button("Remove", role: .destructive, action: remove)
            } message: {
                Text("This removes the saved setup and its API key, if any. Your notes and tags are kept.")
            }
            SettingsPanel(title: "Tagging options", icon: "tag",
                          detail: "Automatic tagging sends a thumbnail or excerpt for each new, untagged capture in this library. Your provider may charge for requests.") {
                SettingsSwitch(title: "Tag new captures", isOn: $library.automaticAITaggingEnabled)
                    .disabled(configuration == nil && !library.automaticAITaggingEnabled)
                Divider()
                SettingsSwitch(title: "Save descriptions when blank",
                               detail: "Batch and automatic tagging in all libraries", isOn: $saveDescriptions)
            }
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
