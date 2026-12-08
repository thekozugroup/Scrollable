import SwiftUI

@MainActor
struct CaptureAITaggingButton: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    @State private var presenting = false

    var body: some View {
        if !item.trashed, Self.imagePath(for: item) != nil {
            Button("Suggest AI Tags & Style…") { presenting = true }
                .sheet(isPresented: $presenting) {
                    CaptureAITaggingReview(item: item, model: model)
                }
                .onChange(of: item.id) { presenting = false }
                .onChange(of: model.vault) { presenting = false }
        }
    }

    fileprivate static func imagePath(for item: Capture) -> String? {
        if item.kind == "image", let image = item.file { return image }
        if let inline = InlineNoteImage.path(in: item) { return inline.path }
        if LinkCoverSource.supported(item) {
            let preference = UserDefaults.standard.string(forKey: LinkCoverSource.preference)
            return LinkCoverSource.image(in: item, preferred: preference.flatMap(LinkCoverSource.init(rawValue:)) ?? .page)
        }
        return item.attachments?.first { ["image", "pdf_thumbnail", "video_thumbnail"].contains($0.kind) }?.fileURL?.path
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
    @State private var appendDescription = false
    @State private var error: String?
    @State private var applied = false

    private struct Review {
        let vault: URL
        let library: UUID
        let captureID: String
        let version: Int
        let priorNote: String?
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
                        Text("Send one thumbnail from this capture to \(provider.endpoint.absoluteString).")
                            .textSelection(.enabled)
                        Text("Model: \(provider.model)").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Set up an image-capable provider in Settings → Capture → AI tagging.")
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
                            .disabled((selected.isEmpty && !appendDescription) || applying)
                    } else if let provider {
                        Button(review == nil ? "Send Thumbnail" : "Try Again") {
                            confirmedProvider = provider
                            generating = true
                        }
                        .disabled(generating)
                    } else if model.openSettings != nil {
                        Button("Open Capture Settings") {
                            UserDefaults.standard.set("capture", forKey: "settingsPane")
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
        appendDescription = false
        let captureID = item.id
        let vault = model.vault
        let library = model.spaceDragLibrary
        do {
            let data = try await VaultRPC.call("agent_read", ["id": captureID], vault: vault)
            let current = try JSONDecoder().decode(Capture.self, from: data)
            guard current.id == captureID, !current.trashed, let version = current.version,
                  let path = CaptureAITaggingButton.imagePath(for: current),
                  path == CaptureAITaggingButton.imagePath(for: item), path.hasPrefix("/") else {
                throw AIError("The capture image changed or is unavailable. Reopen Info and try again.")
            }
            try Task.checkCancellation()
            let image = await Task.detached(priority: .userInitiated) {
                InlineNoteImage.managedData(URL(fileURLWithPath: path), vault: vault).flatMap(CaptureTaggingImage.jpeg)
            }.value
            guard let image else { throw AIError("A supported local thumbnail could not be created for this capture.") }
            guard model.spaceDragLibrary == library, item.id == captureID,
                  CaptureTaggingProvider.decode(configuration) == provider else {
                throw AIError("The capture, library, or provider changed. Try again.")
            }
            try Task.checkCancellation()
            let suggestions = try await provider.suggest(image: image, key: provider.key())
            try Task.checkCancellation()
            guard model.spaceDragLibrary == library, item.id == captureID else { throw CancellationError() }
            let tags = CaptureTaggingProvider.reviewableTags(suggestions.tags, existing: current.tags)
            review = Review(vault: vault, library: library, captureID: captureID, version: version,
                            priorNote: current.user_note,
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
        guard !fields.isEmpty else { return }
        // The reviewed version protects the note and makes the note and tag edits atomic.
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
