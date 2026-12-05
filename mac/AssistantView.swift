import SwiftUI

@MainActor
struct AssistantView: View {
    @ObservedObject var model: LibraryModel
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
    @State private var history: [HistoryItem] = []
    @State private var nextHistoryPage: Int64?
    @State private var historyLoading = false
    @State private var historyError: String?
    @State private var unsaved: String?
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
        let vaultID: String
        let provider: AIProvider
        let modelID: String
        let question: String
        let sources: [AISource]
    }

    private struct Exchange: Codable {
        let id: UUID
        let provider: AIProvider
        let modelID: String
        let question: String
        let text: String
        let sources: [AISource]

        private enum CodingKeys: String, CodingKey {
            case id, provider, modelID = "modelId", question, text, sources
        }
    }

    private struct HistoryItem: Decodable, Identifiable {
        let id: UUID
        let question: String
    }

    private struct HistoryPage: Decodable {
        let items: [HistoryItem]
        let next: Int64?
    }

    private var configuredModel: String { modelID.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if enabled && !configuredModel.isEmpty {
                VStack(alignment: .leading, spacing: 12) { composer }
                    .padding(14)
            } else if let result {
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: result.question).font(.headline).textSelection(.enabled)
                    answer(result)
                }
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
                Button("History", systemImage: "clock") {
                    showingHistory.toggle()
                    if showingHistory && !historyLoading {
                        history = []
                        nextHistoryPage = nil
                        fetchHistory()
                    }
                }
                    .modifier(AssistantHeaderButton())
                    .popover(isPresented: $showingHistory) {
                        if historyLoading && history.isEmpty {
                            ProgressView().padding(14)
                        } else if history.isEmpty {
                            Text(historyError ?? "No conversations yet.").foregroundStyle(.secondary).padding(14)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(history) { exchange in
                                        Button(exchange.question) { reopen(exchange) }
                                        .buttonStyle(.plain)
                                        .lineLimit(2)
                                    }
                                    if let nextHistoryPage {
                                        Button("Load more") { fetchHistory(before: nextHistoryPage) }
                                            .disabled(historyLoading)
                                    }
                                    if let historyError { Text(historyError).foregroundStyle(.secondary) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                            }
                            .frame(width: 240, height: min(240, CGFloat(history.count * 40 + 60)))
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
            if let result { answer(result) }
            Spacer(minLength: 0)
        }
    }

    private func answer(_ exchange: Exchange) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let unsaved { Text(unsaved).foregroundStyle(.secondary) }
                Text("Answer from \(exchange.provider.rawValue)").font(.headline)
                Text(verbatim: exchange.text).textSelection(.enabled)
                if !exchange.sources.isEmpty {
                    Text("Source references").font(.headline)
                    ForEach(exchange.sources) { source in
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

    private func fetchHistory(before: Int64? = nil) {
        guard !historyLoading else { return }
        historyLoading = true
        historyError = nil
        let vault = model.vault, library = model.spaceDragLibrary
        Task {
            defer { historyLoading = false }
            do {
                let args = before.map { ["before": $0] } ?? [:]
                let data = try await VaultRPC.call("assistant_history", args, vault: vault)
                guard model.spaceDragLibrary == library else { return }
                let page = try JSONDecoder().decode(HistoryPage.self, from: data)
                history.append(contentsOf: page.items)
                nextHistoryPage = page.next
            } catch {
                if model.spaceDragLibrary == library { historyError = "Couldn’t load Assistant history." }
            }
        }
    }

    private func reopen(_ item: HistoryItem) {
        guard !historyLoading else { return }
        historyLoading = true
        historyError = nil
        let vault = model.vault, library = model.spaceDragLibrary
        Task {
            defer { historyLoading = false }
            do {
                let data = try await VaultRPC.call("read_assistant_exchange", ["id": item.id.uuidString], vault: vault)
                guard showingHistory, model.spaceDragLibrary == library else { return }
                let exchange = try JSONDecoder().decode(Exchange.self, from: data)
                reset()
                question = exchange.question
                result = exchange
                showingHistory = false
            } catch {
                if model.spaceDragLibrary == library { historyError = "Couldn’t open this exchange." }
            }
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
        guard scope != .search || (!search.isEmpty && search.utf8.count <= 512) else {
            error = "Enter up to 512 UTF-8 bytes of search terms."
            return
        }
        let id = UUID()
        let library = model.spaceDragLibrary
        operation = id
        work = Task {
            defer { finish(id) }
            do {
                struct Identity: Decodable { let id: String }
                let identityData = try await VaultRPC.call("vault_identity", [:], vault: vault)
                let identity = try JSONDecoder().decode(Identity.self, from: identityData)
                var sources: [AISource] = []
                if scope != .questionOnly {
                    var args: [String: Any] = ["scope": "all", "limit": AISource.limit]
                    if scope == .search { args["query"] = search }
                    let data = try await VaultRPC.call("list", args, vault: vault)
                    let captures = try JSONDecoder().decode([Capture].self, from: data)
                    sources = captures.filter { !$0.trashed }.prefix(AISource.limit).enumerated().map { index, capture in
                        AISource(id: index + 1, title: capture.title, body: capture.body, captureID: capture.id)
                    }
                    let current = try await VaultRPC.call("vault_identity", [:], vault: vault)
                    guard try JSONDecoder().decode(Identity.self, from: current).id == identity.id else {
                        throw LibraryFailure("The library changed while preparing the request.")
                    }
                }
                guard operation == id, model.spaceDragLibrary == library else { return }
                pending = Review(vault: vault, vaultID: identity.id, provider: provider, modelID: modelID,
                                 question: question, sources: sources)
            } catch {
                if operation == id { self.error = "Couldn’t prepare the Assistant request." }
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
        unsaved = nil
        work = Task {
            defer { finish(id) }
            do {
                try Task.checkCancellation()
                let text = try await review.provider.send(model: review.modelID, question: review.question, sources: review.sources)
                if operation == id, review.vault == model.vault {
                    let exchange = Exchange(id: review.id, provider: review.provider, modelID: review.modelID,
                                            question: review.question, text: text, sources: review.sources)
                    do {
                        let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(exchange))
                        _ = try await VaultRPC.call("save_assistant_exchange",
                            ["vault_id": review.vaultID, "exchange": fields], vault: review.vault)
                    } catch {
                        if operation == id { unsaved = "Couldn’t save this answer to History." }
                    }
                    if operation == id { result = exchange }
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
        unsaved = nil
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
