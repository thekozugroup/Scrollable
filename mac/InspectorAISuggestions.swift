import SwiftUI

@MainActor
struct InspectorAISuggestions: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    let openReview: () -> Void
    @AppStorage(CaptureAIActionView.enabledPreference) private var enabled = false
    @State private var review: CaptureAIReview?
    @State private var applying = false
    @State private var error: String?

    private struct Snapshot: Equatable {
        let revision: Int
        let generating: Bool
        let enabled: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if enabled, let review, !item.trashed {
                if review.stale {
                    Button("Review outdated AI suggestions", action: openReview).buttonStyle(.link)
                } else {
                    let suggestions = review.suggestions
                    if let title = suggestions.title {
                        Text("Suggested title").font(.headline)
                        Button { accept("title", review: review) } label: {
                            Label(title, systemImage: "sparkle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Use suggested title: \(title)")
                    }
                    let spaces = suggestions.suggestedSpaces
                    if !spaces.isEmpty {
                        Text(spaces.count == 1 ? "Suggested Space" : "Suggested Spaces").font(.headline)
                        ForEach(spaces, id: \.self) { space in
                            Button { accept("space", space: space, review: review) } label: {
                                Label(space, systemImage: "folder.badge.plus")
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Add to suggested Space: \(space)")
                        }
                    }
                    if let tags = suggestions.tags, !tags.isEmpty {
                        Text("Suggested keywords").font(.headline)
                        ForEach(Array(tags.enumerated()), id: \.offset) { _, keyword in
                            Button { accept("tags", keyword: keyword, review: review) } label: {
                                Label(keyword, systemImage: "plus.circle")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Add keyword as tag: \(keyword)")
                        }
                    }
                    if let summary = suggestions.summary {
                        Text("Summary").font(.headline)
                        Text(verbatim: summary).font(.callout).textSelection(.enabled)
                    }
                }
            } else if enabled && model.automaticAIInProgress.contains(item.id) {
                ProgressView("Generating suggestions…").controlSize(.small)
            }
            if let error { Text(error).font(.callout).foregroundStyle(.red) }
        }
        .disabled(applying)
        .task(id: Snapshot(revision: model.overviewRevision, generating: model.automaticAIInProgress.contains(item.id), enabled: enabled)) {
            guard enabled && !item.trashed else { review = nil; return }
            let vault = model.vault
            let state = try? await CaptureAIReviewState.read(item, vault: vault)
            if !Task.isCancelled && vault == model.vault { review = state?.review }
        }
    }

    private func accept(_ field: String, keyword: String? = nil, space: String? = nil, review: CaptureAIReview) {
        let vault = model.vault, library = model.spaceDragLibrary
        applying = true
        error = nil
        Task {
            defer { applying = false }
            do {
                let remaining = try await review.apply([field], keyword: keyword, spaces: space.map { [$0] }, to: item.id, in: vault)
                guard library == model.spaceDragLibrary else { return }
                self.review = remaining
                model.refresh()
            } catch {
                if library == model.spaceDragLibrary { self.error = error.localizedDescription }
            }
        }
    }
}
