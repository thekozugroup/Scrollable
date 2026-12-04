import SwiftUI

@MainActor
struct CaptureAIActionView: View {
    @AppStorage("capture.writingPreferences") private var writingData = Data()
    nonisolated static let enabledPreference = "assistant.captureActionsEnabled"

    let item: Capture
    @ObservedObject var model: LibraryModel
    @AppStorage(Self.enabledPreference) private var enabled = false
    @AppStorage("assistant.provider") private var provider = AIProvider.openAI
    @AppStorage("assistant.model") private var modelID = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    @State private var vault: URL?
    @State private var pending: Task<Void, Never>?
    @State private var review: CaptureAIReview?
    @State private var version: Int?
    @State private var saving = false
    @State private var error: String?
    @State private var accepted: Set<Field> = []
    @State private var acceptedSpaces: Set<String> = []

    private enum Field: String, CaseIterable {
        case title, tags

        var label: String {
            switch self {
            case .title: "Replace title"
            case .tags: "Add tags"
            }
        }
    }

    private var current: Capture? { model.items.first { $0.id == item.id && !$0.trashed } }
    private var request: CaptureAIRequest {
        CaptureAIRequest(id: item.id, title: item.title, body: item.body, spaces: model.spaces,
                         writingPreferences: .decode(writingData))
    }

    var body: some View {
        let request = request
        VStack(alignment: .leading, spacing: 12) {
            Text("Capture AI Actions").font(.title2.bold())
            if enabled {
                if let review {
                    reviewSuggestions(review)
                } else if model.automaticAIInProgress.contains(item.id) {
                    ProgressView("Generating suggestions…")
                } else {
                    reviewRequest(request)
                }
            } else {
                Text("Enable Capture AI Actions in AI settings to request suggestions.")
                Button("Open AI Settings…") {
                    UserDefaults.standard.set("ai", forKey: "settingsPane")
                    openSettings()
                }
                Spacer()
            }
            if let error { Text(error).foregroundStyle(.red) }
            if enabled && review?.stale == true {
                Text("The capture changed after these suggestions were generated. Discard them to request new suggestions.")
                    .foregroundStyle(.secondary)
            } else if enabled && current != item {
                Text("This capture changed or is no longer in the current results. Reopen Capture AI Actions to continue.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button(review == nil ? "Cancel" : "Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(saving)
                if enabled, let review {
                    Button("Discard Suggestions", role: .destructive) { changeReview(review, discard: true) }
                        .disabled(saving)
                    Button("Apply Selected Suggestions") { changeReview(review, discard: false) }
                        .buttonStyle(.borderedProminent)
                        .disabled(saving || review.stale || (accepted.isEmpty && acceptedSpaces.isEmpty) || current != item)
                } else if enabled {
                    if pending != nil { ProgressView().controlSize(.small) }
                    Button("Send to \(provider.rawValue)") { send(request) }
                        .buttonStyle(.borderedProminent)
                        .disabled(pending != nil || version == nil || current != item || model.automaticAIInProgress.contains(item.id))
                }
            }
        }
        .padding(20)
        .frame(width: 540, height: 460)
        .task {
            if vault == nil { vault = model.vault }
            await load()
        }
        .onDisappear { pending?.cancel() }
        .onChange(of: model.vault) { _, _ in dismiss() }
        .onChange(of: model.automaticAIInProgress.contains(item.id)) { _, running in
            if !running { Task { await load() } }
        }
        .onChange(of: provider) { _, _ in reset() }
        .onChange(of: modelID) { _, _ in reset() }
        .onChange(of: enabled) { _, _ in reset() }
    }

    private func reviewRequest(_ request: CaptureAIRequest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Review before sending").font(.headline)
            Text("\(provider.rawValue) · \(modelID.isEmpty ? "Model required" : modelID)")
            Text(provider.destination).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Group {
                        Text("Capture title").bold()
                        Text(verbatim: request.source.title)
                        Text("Body excerpt").bold()
                        Text(verbatim: request.source.excerpt.isEmpty ? "No body text" : request.source.excerpt)
                        Text("Space names").bold()
                        Text(verbatim: request.spaces.isEmpty ? "None" : request.spaces.joined(separator: "\n"))
                    }
                    .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !request.writingPreferences.entries.isEmpty {
                DisclosureGroup("Writing instructions sent with this capture") {
                    ForEach(request.writingPreferences.entries, id: \.0) { entry in
                        LabeledContent(entry.0) { Text(verbatim: entry.1).textSelection(.enabled) }
                    }
                }
            }
            Text("Sends up to 256 UTF-8 bytes of title and 1,200 of body text, plus the space names shown.")
                .foregroundStyle(.secondary)
        }
    }

    private func reviewSuggestions(_ review: CaptureAIReview) -> some View {
        let suggestions = review.suggestions
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Saved suggestions").font(.headline)
                let values: [Field: String] = [
                    .title: suggestions.title,
                    .tags: suggestions.tags?.isEmpty == false ? suggestions.tags?.joined(separator: ", ") : nil
                ].compactMapValues { $0 }
                ForEach(Field.allCases, id: \.self) { field in
                    if let value = values[field] {
                        Toggle(field.label, isOn: Binding(
                            get: { accepted.contains(field) },
                            set: { if $0 { accepted.insert(field) } else { accepted.remove(field) } }
                        ))
                        Text(verbatim: value).textSelection(.enabled)
                    }
                }
                ForEach(suggestions.suggestedSpaces, id: \.self) { space in
                    Toggle("Add to existing Space: \(space)", isOn: Binding(
                        get: { acceptedSpaces.contains(space) },
                        set: { if $0 { acceptedSpaces.insert(space) } else { acceptedSpaces.remove(space) } }
                    ))
                }
                if let summary = suggestions.summary {
                    Text("Suggested Summary").font(.headline)
                    Text(verbatim: summary).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func send(_ request: CaptureAIRequest) {
        guard enabled, pending == nil, let vault, vault == model.vault, current == item, let version else { return }
        let provider = provider
        let modelID = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        error = nil
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            do {
                review = try await CaptureAIReviewState.generate(request, provider: provider, model: modelID,
                    captureID: item.id, version: version, vault: vault) { enabled && vault == model.vault && current == item }
                if review != nil && vault == model.vault { model.refresh() }
            } catch {
                if !Task.isCancelled {
                    self.error = (error as? AIError)?.localizedDescription ?? (error as? LibraryFailure)?.localizedDescription
                        ?? "Couldn’t get suggestions from \(provider.rawValue)."
                }
            }
        }
    }

    private func load() async {
        guard let vault else { return }
        do {
            let state = try await CaptureAIReviewState.read(item, vault: vault)
            guard !Task.isCancelled, vault == model.vault else { return }
            review = state.review
            version = state.same_source ? state.version : nil
            if !state.same_source { error = "This capture changed. Reopen Capture AI Actions to continue." }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func changeReview(_ review: CaptureAIReview, discard: Bool) {
        guard enabled, !saving, let vault, vault == model.vault, discard || current == item else { return }
        saving = true
        error = nil
        let spaces = review.suggestions.suggestedSpaces.filter { acceptedSpaces.contains($0) }
        let fields = Field.allCases.filter { accepted.contains($0) }.map(\.rawValue) + (spaces.isEmpty ? [] : ["space"])
        Task {
            defer { saving = false }
            do {
                if discard {
                    _ = try await VaultRPC.call("discard_ai_review", ["id": item.id, "review_id": review.id], vault: vault)
                } else {
                    _ = try await review.apply(fields, spaces: spaces.isEmpty ? nil : spaces, to: item.id, in: vault)
                }
                if vault == model.vault { model.refresh() }
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func reset() {
        pending?.cancel()
        pending = nil
        error = nil
        accepted.removeAll()
        acceptedSpaces.removeAll()
    }
}
