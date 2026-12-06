import AppKit
import SwiftUI

struct CaptureInfoSource: View {
    let item: Capture
    let vault: URL
    let save: (URL?, Capture, URL) async throws -> Void

    @State private var original: Capture?
    @State private var draft = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("URL").foregroundStyle(.secondary)
                Spacer(minLength: 2)
                if original != nil {
                    TextField("Add a source URL", text: $draft)
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing)
                        .focused($focused)
                        .onSubmit(submit)
                        .onExitCommand { if !busy { closeEditor() } }
                        .disabled(busy)
                        .accessibilityAction(named: Text("Save source URL"), submit)
                } else if let raw = item.url, !raw.isEmpty {
                    let url = LibraryClipboard.webURL(raw)
                    Button(action: edit) {
                        Text(url?.host ?? raw).lineLimit(1).truncationMode(.middle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit source")
                    .accessibilityValue(raw)
                    .disabled(item.trashed)
                    if let url {
                        Link(destination: url) { Image(systemName: "arrow.up.right") }
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Open \(url.host ?? "source")")
                    }
                } else if !item.trashed {
                    Button("Add a source URL", action: edit)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                } else {
                    Text("—").foregroundStyle(.secondary)
                }
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
        }
    }

    private func edit() {
        original = item
        draft = item.url ?? ""
        Task { @MainActor in
            await Task.yield()
            if original != nil { focused = true }
        }
    }

    private func closeEditor() {
        original = nil
        error = nil
        focused = false
    }

    private func submit() {
        guard let original, !busy else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = LibraryClipboard.webURL(text)
        let requiresSource = ["link", "url", "article", "web"].contains(original.kind.lowercased())
        guard url != nil || (text.isEmpty && !requiresSource) else {
            error = "Enter an HTTP or HTTPS URL."
            return
        }
        if original.url == url?.absoluteString { closeEditor(); return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await save(url, original, vault)
                closeEditor()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct CaptureInfoOriginal: View {
    let file: URL

    var body: some View {
        HStack(spacing: 8) {
            Text("On this Mac").foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.path, forType: .string)
            } label: {
                Text(file.path).lineLimit(1).truncationMode(.head)
            }
            .buttonStyle(.plain)
            .help(file.path)
            .accessibilityLabel("Copy path")
            .accessibilityValue(file.path)
            Button("Show in Finder", systemImage: "folder.fill") {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
    }
}

struct CaptureInfoComments: View {
    let item: Capture
    let vault: URL
    let refresh: () -> Void

    @State private var comments: [ReaderAnnotation] = []
    @State private var draft = ""
    @State private var busy = false
    @State private var error: String?
    @State private var ready = false

    private struct Revision: Equatable {
        let id: String
        let updated: Int?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Comments").font(.caption.weight(.medium)).textCase(.uppercase)
                .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            Divider().opacity(0.5)
            ForEach(comments) { comment in
                card(comment)
            }
            if !item.trashed {
                HStack(spacing: 5) {
                    TextField("Add a comment…", text: $draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...4)
                        .onSubmit(post)
                    Button("Send", systemImage: "arrow.up", action: post)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .disabled(!ready || busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(8)
                .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
                if !ready { Button("Retry") { Task { await load() } } }
            }
        }
        .task(id: Revision(id: item.id, updated: item.updated_at)) { await load() }
    }

    private func card(_ comment: ReaderAnnotation) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            CaptureMarkdownView(text: comment.text).font(.callout)
            if let created = comment.created_at {
                Text(Date(timeIntervalSince1970: Double(created)), style: .relative)
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Copy")) { copy(comment) }
        .accessibilityActions {
            if !item.trashed && !busy {
                Button("Delete") { remove(comment) }
            }
        }
        .contextMenu {
            Button("Copy") { copy(comment) }
            if !item.trashed {
                Button("Delete", role: .destructive) { remove(comment) }.disabled(busy)
            }
        }
    }

    private func copy(_ comment: ReaderAnnotation) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(comment.text, forType: .string)
    }

    private func readComments() async throws -> [ReaderAnnotation] {
        try JSONDecoder().decode([ReaderAnnotation].self, from: await VaultRPC.call(
            "annotations", ["id": item.id], vault: vault))
            .filter { $0.kind == "comment" }
    }

    private func load() async {
        guard !busy else { return }
        do {
            let rows = try await readComments()
            try Task.checkCancellation()
            guard !busy else { return }
            comments = rows
            ready = true
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func post() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        mutate {
            let data = try await VaultRPC.call("add_annotation", ["id": item.id, "kind": "comment", "text": text], vault: vault)
            if draft.trimmingCharacters(in: .whitespacesAndNewlines) == text { draft = "" }
            comments.append(try JSONDecoder().decode(ReaderAnnotation.self, from: data))
        }
    }

    private func remove(_ comment: ReaderAnnotation) {
        mutate {
            let current = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call(
                "agent_read", ["id": item.id], vault: vault))
            guard !current.trashed, current.annotations?.contains(comment) == true, let version = current.version else {
                throw LibraryFailure("The comment changed. Reopen Info and try again.")
            }
            _ = try await VaultRPC.call("agent_update_receipt", ["id": item.id, "if_version": version,
                "remove_comments": [comment.key]], vault: vault)
            comments.removeAll { $0.key == comment.key }
        }
    }

    private func mutate(_ change: @escaping () async throws -> Void) {
        guard ready, !busy, !item.trashed else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await change()
                refresh()
                comments = try await readComments()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
