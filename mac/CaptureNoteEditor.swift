import SwiftUI

struct CaptureNoteEditor: View {
    let item: Capture
    let model: LibraryModel
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let note = item.user_note, !note.isEmpty {
                Text("Capture Note").font(.subheadline.weight(.semibold))
                Text(note).font(.callout).textSelection(.enabled)
            }
            if !item.trashed {
                Button(item.user_note == nil ? "Add a Note…" : "Edit Note…", systemImage: "square.and.pencil") {
                    isEditing = true
                }
                .popover(isPresented: $isEditing, arrowEdge: .leading) {
                    CaptureNoteForm(model: model, item: item)
                }
            }
        }
    }
}

private struct CaptureNoteForm: View {
    @Environment(\.dismiss) private var dismiss
    let model: LibraryModel
    let item: Capture
    @State private var draft: String
    @State private var initial: String?
    @State private var target: URL
    @State private var library: UUID
    @State private var busy = false
    @State private var failure: String?

    @MainActor init(model: LibraryModel, item: Capture) {
        self.model = model
        self.item = item
        _draft = State(initialValue: item.user_note ?? "")
        _initial = State(initialValue: item.user_note)
        _target = State(initialValue: model.vault)
        _library = State(initialValue: model.spaceDragLibrary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Capture Note").font(.headline)
            TextEditor(text: $draft)
                .font(.body)
                .frame(minHeight: 100)
                .accessibilityLabel("Capture Note")
            if let failure { Text(failure).font(.callout).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft == (initial ?? ""))
            }
        }
        .padding(16)
        .frame(width: 320)
        .disabled(busy)
    }

    private func save() {
        let value = draft
        busy = true
        failure = nil
        Task {
            defer { busy = false }
            do {
                try await model.saveUserNote(value, prior: initial, id: item.id, in: target, library: library)
                dismiss()
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

extension LibraryModel {
    func saveUserNote(_ text: String, prior: String?, id: String, in target: URL, library: UUID) async throws {
        let data = try await VaultRPC.call("agent_read", ["id": id], vault: target)
        let saved = try JSONDecoder().decode(Capture.self, from: data)
        guard saved.user_note == prior else { throw LibraryFailure("This note changed. Reopen it before saving.") }
        guard vault == target, spaceDragLibrary == library, let version = saved.version else {
            throw LibraryFailure("The active library changed.")
        }
        guard !saved.trashed else { throw LibraryFailure("This capture is in Trash.") }
        let value: Any = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? NSNull() : text
        _ = try await VaultRPC.call("receipt_update", ["id": id, "if_version": version, "user_note": value], vault: target)
        if vault == target, spaceDragLibrary == library { refresh() }
    }
}
