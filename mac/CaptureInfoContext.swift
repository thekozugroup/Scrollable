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
