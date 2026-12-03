import SwiftUI

@MainActor
struct AssistantView: View {
    @ObservedObject var model: LibraryModel
    @AppStorage("assistant.enabled") private var enabled = false
    @AppStorage("assistant.provider") private var provider = AIProvider.openAI
    @AppStorage("assistant.model") private var modelID = ""
    @Environment(\.openSettings) private var openSettings

    @State private var question = ""
    @State private var scope = Scope.questionOnly
    @State private var search = ""
    @State private var pending: Review?
    @State private var result: ResultText?
    @State private var work: Task<Void, Never>?
    @State private var operation: UUID?
    @State private var error: String?

    private enum Scope: String, CaseIterable {
        case questionOnly = "Question only"
        case search = "Search captures"
        case recent = "Recent captures"
    }

    private struct Review: Identifiable {
        let id = UUID()
        let vault: URL
        let provider: AIProvider
        let modelID: String
        let question: String
        let sources: [AISource]
    }

    private struct ResultText {
        let text: String
        let review: Review
    }

    private var configuredModel: String { modelID.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Library Assistant").font(.title2.bold())
                Spacer()
                Button("Assistant Settings…") {
                    UserDefaults.standard.set("assistant", forKey: "settingsPane")
                    openSettings()
                }
            }
            if enabled {
                composer
            } else {
                Text("Enable the assistant and choose a provider in Settings.")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(minWidth: 500, minHeight: 380)
        .sheet(item: $pending) { review in
            reviewSheet(review)
        }
        .onChange(of: model.vault) { _, _ in reset() }
        .onChange(of: enabled) { _, _ in reset() }
        .onChange(of: provider) { _, _ in reset() }
        .onChange(of: modelID) { _, _ in reset() }
        .onDisappear { reset() }
    }

    private var composer: some View {
        Group {
            Text("\(provider.rawValue) · \(configuredModel.isEmpty ? "Model required" : configuredModel)")
                .foregroundStyle(.secondary)
            Picker("Capture scope", selection: $scope) {
                ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if scope == .search {
                TextField("Capture search terms", text: $search)
                    .textFieldStyle(.roundedBorder)
            }
            TextField("Question", text: $question, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...6)
            HStack {
                if operation != nil {
                    ProgressView().controlSize(.small)
                    Button("Cancel", action: cancel)
                } else {
                    Button("Review Request", action: prepare)
                        .buttonStyle(.borderedProminent)
                        .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  || (scope == .search && search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                }
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            if let result {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Answer from \(result.review.provider.rawValue)").font(.headline)
                        Text(verbatim: result.text).textSelection(.enabled)
                        if !result.review.sources.isEmpty {
                            Text("Source references").font(.headline)
                            ForEach(result.review.sources) { source in
                                DisclosureGroup {
                                    Text(verbatim: source.excerpt).textSelection(.enabled)
                                    Text("Capture ID: \(source.captureID)")
                                        .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                } label: {
                                    Text("[\(source.id)] \(source.title)")
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func reviewSheet(_ review: Review) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review request").font(.title2.bold())
            Text("\(review.provider.rawValue) · \(review.modelID)")
            Text("Destination: \(review.provider.destination)").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Question").font(.headline)
                    Text(verbatim: review.question).textSelection(.enabled)
                    Text("Capture excerpts (\(review.sources.count))").font(.headline)
                    ForEach(review.sources) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("[\(source.id)] \(source.title)").bold()
                            Text(verbatim: source.excerpt).textSelection(.enabled)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Cancel") { pending = nil }.keyboardShortcut(.cancelAction)
                Button("Send to \(review.provider.rawValue)") { send(review) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 520, height: 430)
    }

    private func prepare() {
        error = nil
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard enabled, operation == nil, !question.isEmpty else { return }
        guard question.utf8.count <= AISource.questionBytes else {
            error = "Shorten the question to 4,096 UTF-8 bytes or fewer."
            return
        }
        let provider = provider, modelID = configuredModel, vault = model.vault
        do {
            try provider.validateModel(modelID)
        } catch {
            self.error = error.localizedDescription
            return
        }
        let scope = scope
        if scope == .questionOnly {
            pending = Review(vault: vault, provider: provider, modelID: modelID, question: question, sources: [])
            return
        }
        guard scope != .search || (!search.isEmpty && search.utf8.count <= 512) else {
            error = "Enter up to 512 UTF-8 bytes of search terms."
            return
        }
        let id = UUID()
        operation = id
        work = Task {
            defer { finish(id) }
            do {
                var args: [String: Any] = ["scope": "all", "limit": AISource.limit]
                if scope == .search { args["query"] = search }
                let data = try await VaultRPC.call("list", args, vault: vault)
                guard operation == id, vault == model.vault else { return }
                let captures = try JSONDecoder().decode([Capture].self, from: data)
                let sources = captures.filter { !$0.trashed }.prefix(AISource.limit).enumerated().map { index, capture in
                    AISource(id: index + 1, title: capture.title, body: capture.body, captureID: capture.id)
                }
                pending = Review(vault: vault, provider: provider, modelID: modelID, question: question, sources: sources)
            } catch {
                if operation == id { self.error = "Couldn’t load capture excerpts." }
            }
        }
    }

    private func send(_ review: Review) {
        pending = nil
        guard enabled, operation == nil, review.vault == model.vault,
              review.provider == provider, review.modelID == configuredModel else { return }
        let id = UUID()
        operation = id
        error = nil
        result = nil
        work = Task {
            defer { finish(id) }
            do {
                try Task.checkCancellation()
                let text = try await review.provider.send(model: review.modelID, question: review.question, sources: review.sources)
                if operation == id, review.vault == model.vault { result = ResultText(text: text, review: review) }
            } catch {
                if operation == id {
                    self.error = (error as? AIError)?.localizedDescription ?? "Couldn’t get an answer from \(review.provider.rawValue)."
                }
            }
        }
    }

    private func finish(_ id: UUID) {
        if operation == id {
            operation = nil
            work = nil
        }
    }

    private func cancel() {
        operation = nil
        work?.cancel()
        work = nil
    }

    private func reset() {
        cancel()
        pending = nil
        result = nil
        question = ""
        search = ""
        scope = .questionOnly
        error = nil
    }
}

@MainActor
struct AISettings: View {
    @AppStorage(CaptureAIActionView.enabledPreference) private var captureAIEnabled = false
    @AppStorage("assistant.enabled") private var enabled = false
    @AppStorage("assistant.provider") private var provider = AIProvider.openAI
    @AppStorage("assistant.model") private var modelID = ""
    @State private var key = ""
    @State private var status: String?

    var body: some View {
        Form {
            Toggle("Enable Library Assistant", isOn: $enabled)
            Toggle("Enable Capture AI Actions", isOn: $captureAIEnabled)
            Text("Review the selected capture and provider before each request. Apply only the suggestions you select.")
                .foregroundStyle(.secondary)
            Picker("Provider", selection: Binding(get: { provider }, set: { selected in
                guard provider != selected else { return }
                key = ""
                status = nil
                modelID = ""
                provider = selected
            })) {
                ForEach(AIProvider.allCases) { Text($0.rawValue).tag($0) }
            }
            TextField("Model ID", text: $modelID)
            if provider.requiresKey {
                SecureField("API key", text: $key)
                HStack {
                    Button("Save Key") { changeKey(remove: false) }.disabled(key.isEmpty)
                    Button("Remove Saved Key") { changeKey(remove: true) }
                }
                Text("Keys are stored in macOS Keychain.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Enter the name of a downloaded model. Ollama must be running on this Mac on port 11434.")
                    .foregroundStyle(.secondary)
            }
            if let status { Text(status) }
        }
        .formStyle(.grouped)
    }

    private func changeKey(remove: Bool) {
        do {
            if remove {
                try provider.removeKey()
            } else {
                try provider.saveKey(key.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            key = ""
            status = remove ? "Saved key removed." : "Key saved."
        } catch {
            status = error.localizedDescription
        }
    }
}
