import SwiftUI

@MainActor
struct AssistantView: View {
    @ObservedObject var model: LibraryModel
    @Binding var history: [Exchange]
    let close: () -> Void
    @AppStorage("assistant.enabled") private var enabled = false
    @AppStorage("assistant.provider") private var provider = AIProvider.openAI
    @AppStorage("assistant.model") private var modelID = ""
    @Environment(\.openSettings) private var openSettings

    @State private var question = ""
    @State private var scope = Scope.questionOnly
    @State private var search = ""
    @State private var pending: Review?
    @State private var result: Exchange?
    @State private var showingHistory = false
    @State private var work: Task<Void, Never>?
    @State private var operation: UUID?
    @State private var error: String?

    private enum Scope: String, CaseIterable {
        case questionOnly = "Question only"
        case search = "Search captures"
        case recent = "Recent captures"
    }

    struct Review: Identifiable {
        let id = UUID()
        let vault: URL
        let provider: AIProvider
        let modelID: String
        let question: String
        let sources: [AISource]
    }

    struct Exchange: Identifiable {
        let text: String
        let review: Review
        var id: UUID { review.id }
    }

    private var configuredModel: String { modelID.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if enabled && !configuredModel.isEmpty {
                VStack(alignment: .leading, spacing: 12) { composer }
                    .padding(14)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 5)
                        .accessibilityHidden(true)
                    Text("Finish Assistant setup").font(.headline)
                    Text("Connect a provider to use the Assistant.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Open AI settings") {
                        UserDefaults.standard.set(enabled ? "providers" : "ai", forKey: "settingsPane")
                        openSettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .padding(.top, 4)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $pending) { review in
            reviewSheet(review)
        }
        .onChange(of: model.vault) { _, _ in reset() }
        .onChange(of: enabled) { _, _ in reset() }
        .onChange(of: provider) { _, _ in reset() }
        .onChange(of: modelID) { _, _ in reset() }
        .onDisappear { reset() }
    }

    private var header: some View {
        ZStack {
            Text("Assistant").font(.headline).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("New chat", systemImage: "plus", action: reset)
                    .modifier(AssistantHeaderButton())
                Spacer()
                Button("History", systemImage: "clock") { showingHistory.toggle() }
                    .modifier(AssistantHeaderButton())
                    .popover(isPresented: $showingHistory) {
                        if history.isEmpty {
                            Text("No conversations yet.").foregroundStyle(.secondary).padding(14)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(history) { exchange in
                                        Button(exchange.review.question) {
                                            reset()
                                            question = exchange.review.question
                                            result = exchange
                                            showingHistory = false
                                        }
                                        .buttonStyle(.plain)
                                        .lineLimit(2)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                            }
                            .frame(width: 240, height: min(240, CGFloat(history.count * 40 + 24)))
                        }
                    }
                Button("Close assistant", systemImage: "xmark", action: close)
                    .modifier(AssistantHeaderButton())
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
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
                if operation == id, review.vault == model.vault {
                    let exchange = Exchange(text: text, review: review)
                    result = exchange
                    history.insert(exchange, at: 0)
                }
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

private struct AssistantHeaderButton: ViewModifier {
    func body(content: Content) -> some View {
        content
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .frame(width: 34, height: 34)
            .overlay { Circle().strokeBorder(.quaternary).allowsHitTesting(false) }
    }
}
