import SwiftUI

@MainActor
struct CaptureAIActionView: View {
    @AppStorage("capture.writingPreferences") private var writingData = Data()
    static let enabledPreference = "assistant.captureActionsEnabled"

    let item: Capture
    @ObservedObject var model: LibraryModel
    @AppStorage(Self.enabledPreference) private var enabled = false
    @AppStorage("assistant.provider") private var provider = AIProvider.openAI
    @AppStorage("assistant.model") private var modelID = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    @State private var vault: URL?
    @State private var pending: Task<Void, Never>?
    @State private var suggestions: CaptureAISuggestions?
    @State private var error: String?
    @State private var accepted: Set<Field> = []

    private enum Field: String, CaseIterable {
        case title = "Replace title"
        case summary = "Append summary to body"
        case tags = "Add tags"
        case space = "Add to existing space"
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
                if let suggestions {
                    reviewSuggestions(suggestions)
                } else {
                    reviewRequest(request)
                }
            } else {
                Text("Enable Capture AI Actions in AI settings to request suggestions.")
                Button("Open AI Providers Settings…") {
                    UserDefaults.standard.set("providers", forKey: "settingsPane")
                    openSettings()
                }
                Spacer()
            }
            if let error { Text(error).foregroundStyle(.red) }
            if enabled && current != item {
                Text("This capture changed or is no longer in the current results. Reopen Capture AI Actions to continue.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if enabled, let suggestions {
                    Button("Apply Selected Suggestions") { apply(suggestions) }
                        .buttonStyle(.borderedProminent)
                        .disabled(accepted.isEmpty || current != item)
                } else if enabled {
                    if pending != nil { ProgressView().controlSize(.small) }
                    Button("Send to \(provider.rawValue)") { send(request) }
                        .buttonStyle(.borderedProminent)
                        .disabled(pending != nil || current != item)
                }
            }
        }
        .padding(20)
        .frame(width: 540, height: 460)
        .onAppear { if vault == nil { vault = model.vault } }
        .onDisappear { pending?.cancel() }
        .onChange(of: model.vault) { _, _ in dismiss() }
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

    private func reviewSuggestions(_ suggestions: CaptureAISuggestions) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Choose which suggestions to apply.").font(.headline)
                let values: [Field: String] = [
                    .title: suggestions.title,
                    .summary: suggestions.summary,
                    .tags: suggestions.tags?.isEmpty == false ? suggestions.tags?.joined(separator: ", ") : nil,
                    .space: suggestions.space
                ].compactMapValues { $0 }
                ForEach(Field.allCases, id: \.self) { field in
                    if let value = values[field] {
                        Toggle(field.rawValue, isOn: Binding(
                            get: { accepted.contains(field) },
                            set: { if $0 { accepted.insert(field) } else { accepted.remove(field) } }
                        ))
                        Text(verbatim: value).textSelection(.enabled)
                    }
                }
                if values.isEmpty { Text("The provider returned no usable suggestions.") }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func send(_ request: CaptureAIRequest) {
        guard enabled, pending == nil, vault == model.vault, current == item else { return }
        let provider = provider
        let modelID = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        error = nil
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            do {
                let text = try await provider.send(model: modelID, question: request.question, sources: [request.source],
                                                   instruction: request.instructions)
                try Task.checkCancellation()
                suggestions = try CaptureAISuggestions.parse(text, spaces: request.spaces)
            } catch {
                if !Task.isCancelled {
                    self.error = (error as? AIError)?.localizedDescription ?? "Couldn’t get suggestions from \(provider.rawValue)."
                }
            }
        }
    }

    private func apply(_ suggestions: CaptureAISuggestions) {
        guard enabled, vault == model.vault, current == item else { return }
        var fields: [String: Any] = [:]
        if accepted.contains(.title), let title = suggestions.title { fields["title"] = title }
        if accepted.contains(.summary), let summary = suggestions.summary {
            fields["body"] = item.body.isEmpty ? summary : item.body + "\n\n" + summary
        }
        if accepted.contains(.tags), let tags = suggestions.tags {
            var merged = item.tags
            for tag in tags where !merged.contains(tag) { merged.append(tag) }
            fields["tags"] = merged
        }
        if accepted.contains(.space), let space = suggestions.space {
            let matches = model.spaceRows.filter { $0.name == space }
            guard matches.count == 1, let match = matches.first else {
                error = "The suggested space is missing or ambiguous. Deselect it to apply the other suggestions."
                return
            }
            let ids = item.space_ids ?? item.spaces
            if !ids.contains(match.selector) { fields["spaces"] = ids + [match.selector] }
        }
        if !fields.isEmpty { model.update(item.id, fields) }
        dismiss()
    }

    private func reset() {
        pending?.cancel()
        pending = nil
        suggestions = nil
        error = nil
        accepted.removeAll()
    }
}
