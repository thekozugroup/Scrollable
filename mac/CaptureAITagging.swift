import SwiftUI

@MainActor
struct CaptureAITaggingButton: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    @State private var presenting = false

    var body: some View {
        if CaptureTaggingInput.supports(item) {
            Button("Suggest AI Tags & Style…") { presenting = true }
                .sheet(isPresented: $presenting) {
                    CaptureAITaggingReview(item: item, model: model)
                }
                .onChange(of: item.id) { presenting = false }
                .onChange(of: model.vault) { presenting = false }
        }
    }

}

@MainActor
private struct CaptureAITaggingReview: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CaptureTaggingProvider.preference) private var configuration = Data()
    @State private var confirmedProvider: CaptureTaggingProvider?
    @State private var generating = false
    @State private var applying = false
    @State private var review: Review?
    @State private var selected: Set<String> = []
    @State private var saveDescription = false
    @State private var appendDescription = false
    @State private var error: String?
    @State private var applied = false

    private struct Review {
        let vault: URL
        let library: UUID
        let captureID: String
        let version: Int
        let priorNote: String?
        let descriptionToSave: String?
        let suggestions: CaptureStyleSuggestions

        var hasSuggestions: Bool { !suggestions.tags.isEmpty || suggestions.description != nil }
    }

    var body: some View {
        let provider = CaptureTaggingProvider.decode(configuration)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("AI Tags & Style").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text(item.displayTitle).foregroundStyle(.secondary).lineLimit(2)
            }
            .padding(20)

            if let review, review.hasSuggestions, !applied {
                Form {
                    if let description = review.suggestions.description {
                        Section("Style description") {
                            Text(verbatim: description).textSelection(.enabled)
                            if review.descriptionToSave != nil {
                                Toggle("Save as capture description", isOn: $saveDescription)
                                    .toggleStyle(.checkbox)
                            }
                            Toggle("Append to general note", isOn: $appendDescription)
                                .toggleStyle(.checkbox)
                        }
                    }
                    if !review.suggestions.tags.isEmpty {
                        Section("Suggested tags") {
                            ForEach(review.suggestions.tags, id: \.self) { tag in
                                Toggle(isOn: Binding(get: { selected.contains(tag) }, set: { enabled in
                                    if enabled { selected.insert(tag) } else { selected.remove(tag) }
                                })) {
                                    Text(verbatim: tag)
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(height: review.suggestions.tags.isEmpty ? 225 : review.suggestions.description == nil ? 240 : 340)
                .disabled(applying)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if applied {
                        Text("Changes saved to the capture.")
                    } else if let provider {
                        if review != nil { Text("The provider returned no usable suggestions.") }
                        Text("Send a thumbnail or a short saved excerpt to \(provider.endpoint.host ?? provider.preset.rawValue).")
                            .textSelection(.enabled)
                        Text("Model: \(provider.model)").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Set up an image-capable provider in Settings → Providers → AI Tagging.")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            if let error {
                Text(error).foregroundStyle(.red).textSelection(.enabled)
                    .padding(.horizontal, 20).padding(.bottom, 12)
            }
            Divider()
            HStack {
                if generating || applying {
                    ProgressView(generating ? "Requesting suggestions…" : "Saving changes…")
                        .controlSize(.small)
                }
                Spacer()
                Button(applied ? "Done" : "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    .disabled(applying)
                if !applied {
                    if let review, review.hasSuggestions {
                        Button("Apply Changes") { applying = true }
                            .keyboardShortcut(.defaultAction)
                            .disabled((selected.isEmpty && !saveDescription && !appendDescription) || applying)
                    } else if let provider {
                        Button(review == nil && error == nil ? "Get Suggestions" : "Try Again") {
                            confirmedProvider = provider
                            generating = true
                        }
                        .disabled(generating)
                    } else if model.openSettings != nil {
                        Button("Open Capture Settings") {
                            UserDefaults.standard.set("ai-tagging", forKey: "settingsPane")
                            dismiss()
                            model.openSettings?()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 460)
        .interactiveDismissDisabled(applying)
        .task(id: generating) {
            if generating, let confirmedProvider { await suggest(using: confirmedProvider) }
        }
        .task(id: applying) { if applying { await apply() } }
    }

    private func suggest(using provider: CaptureTaggingProvider) async {
        defer { generating = false }
        error = nil
        review = nil
        saveDescription = false
        appendDescription = false
        let captureID = item.id
        let vault = model.vault
        let library = model.spaceDragLibrary
        do {
            let data = try await VaultRPC.call("agent_read", ["id": captureID], vault: vault)
            let current = try JSONDecoder().decode(Capture.self, from: data)
            guard current.id == captureID, !current.trashed, let version = current.version,
                  CaptureTaggingInput.supports(current) else {
                throw AIError("This capture no longer has supported content. Reopen Info and try again.")
            }
            try Task.checkCancellation()
            let image = await CaptureTaggingInput.image(from: CaptureTaggingInput.imagePath(for: current), in: vault)
            let text = image == nil ? CaptureTaggingInput.text(for: current) : nil
            guard image != nil || text != nil else { throw AIError("Palette couldn’t read a supported thumbnail or excerpt.") }
            guard model.spaceDragLibrary == library, item.id == captureID,
                  CaptureTaggingProvider.decode(configuration) == provider else {
                throw AIError("The capture, library, or provider changed. Try again.")
            }
            try Task.checkCancellation()
            let suggestions = try await provider.styleSuggestions(image: image, text: text, key: provider.key())
            try Task.checkCancellation()
            guard model.spaceDragLibrary == library, item.id == captureID else { throw CancellationError() }
            let tags = CaptureTaggingProvider.reviewableTags(suggestions.tags, existing: current.tags)
            review = Review(vault: vault, library: library, captureID: captureID, version: version,
                            priorNote: current.user_note,
                            descriptionToSave: suggestions.descriptionToFill(existing: current.description),
                            suggestions: CaptureStyleSuggestions(tags: tags, description: suggestions.description))
            selected = Set(tags)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func apply() async {
        defer { applying = false }
        guard let review, review.captureID == item.id, review.vault == model.vault,
              review.library == model.spaceDragLibrary else {
            error = "The active capture changed. Reopen Info and try again."
            return
        }
        var fields = review.suggestions.changes(selectedTags: selected, appendDescription: appendDescription,
                                                priorNote: review.priorNote)
        if saveDescription, let description = review.descriptionToSave { fields["fill_description"] = description }
        guard !fields.isEmpty else { return }
        // The reviewed version protects edits made while suggestions were open.
        fields["id"] = review.captureID
        fields["if_version"] = review.version
        error = nil
        do {
            try Task.checkCancellation()
            _ = try await VaultRPC.call("receipt_update", fields, vault: review.vault)
            if review.library == model.spaceDragLibrary { model.refresh() }
            applied = true
        } catch {
            if !Task.isCancelled {
                self.error = "Changes could not be saved. Reopen Info if the capture changed. \(error.localizedDescription)"
            }
        }
    }
}
