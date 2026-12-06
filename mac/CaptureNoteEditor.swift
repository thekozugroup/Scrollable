import SwiftUI

struct CaptureInspector<Content: View>: View {
    let item: Capture
    let model: LibraryModel
    @ViewBuilder var content: (CaptureNoteEditor, Bool) -> Content
    @StateObject private var session = CaptureNoteEditor.Session()
    @State private var expanded = false

    var body: some View {
        content(CaptureNoteEditor(item: item, model: model, expansion: $expanded, session: session), expanded)
    }
}

struct CaptureNoteEditor: View {
    let item: Capture
    let model: LibraryModel
    var expansion: Binding<Bool>? = nil
    @FocusState private var focused: Bool
    @StateObject var session = Session()

    struct Document {
        let note: String?
        let vault: URL
        let library: UUID
    }

    final class Session: ObservableObject {
        @Published var document: Document?
        @Published var draft = ""
        @Published var busy = false
        @Published var failure: String?
    }

    private var expanded: Bool { expansion?.wrappedValue == true }
    private var card: Color { Color.primary.opacity(0.055) }

    var body: some View {
        Group {
            if session.document != nil {
                editor
            } else if item.trashed {
                if let note = item.user_note { notePreview(note).textSelection(.enabled) }
            } else {
                Button(action: start) { notePreview(item.user_note) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add a note")
                    .accessibilityValue(item.user_note ?? "")
            }
        }
    }

    private func notePreview(_ note: String?) -> some View {
        Group {
            if let note, !note.isEmpty {
                CaptureMarkdownView(text: note)
            } else {
                Text("Add a note").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(card, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }

    private func start() {
        session.draft = item.user_note ?? ""
        session.document = Document(note: item.user_note, vault: model.vault, library: model.spaceDragLibrary)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            if expanded {
                Text(item.displayTitle).font(.headline)
                Divider()
            }
            ZStack(alignment: .topLeading) {
                TextEditor(text: $session.draft)
                    .font(.callout)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .accessibilityLabel("Note")
                if session.draft.isEmpty {
                    Text("Write a note").font(.callout).foregroundStyle(.secondary)
                        .padding(.leading, 5)
                        .padding(.top, 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if expansion != nil && !expanded {
                    Button("Open note in a bigger page", systemImage: "arrow.up.left.and.arrow.down.right") {
                        expansion?.wrappedValue = true
                        focused = true
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .padding(4)
                    .background(.background, in: Circle())
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(minHeight: 78, maxHeight: expanded ? .infinity : 90)
            .padding(.trailing, expansion != nil && !expanded ? 10 : 0)
            if let failure = session.failure {
                Text(failure).font(.caption).foregroundStyle(.red)
                Button("Discard Draft") { finish() }
            }
            HStack {
                Text("⌘↩ done").foregroundStyle(.secondary)
                Spacer()
                if !expanded { Text("Markdown").foregroundStyle(.secondary) }
                Button("Done", action: save)
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.return, modifiers: .command)
            }
            .font(.caption)
        }
        .padding(12)
        .background(expanded ? Color.clear : card, in: RoundedRectangle(cornerRadius: 12))
        .disabled(session.busy)
        .task { focused = true }
        .onExitCommand(perform: save)
    }

    private func finish() {
        expansion?.wrappedValue = false
        session.document = nil
        session.failure = nil
    }

    private func save() {
        guard let document = session.document, !session.busy else { return }
        let value = session.draft
        guard value != (document.note ?? "") else { finish(); return }
        session.busy = true
        session.failure = nil
        Task {
            defer { session.busy = false }
            do {
                try await model.saveUserNote(value, prior: document.note, id: item.id,
                                             in: document.vault, library: document.library)
                finish()
            } catch {
                session.failure = error.localizedDescription
                focused = true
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
