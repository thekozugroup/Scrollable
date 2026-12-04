import AppKit
import SwiftUI

struct CaptureReceipt: Equatable {
    let captureID: String
    let title: String
    let detail: String?
    let destination: String?
    let destinationSpace: String?
    let vault: URL
    let library: UUID
    let persistent: Bool
    let reused: Bool
    let pinned: Bool
    let batchIDs: [String]

    var savedCount: Int { max(1, batchIDs.count) }

    func openTitle(destination: String?) -> String {
        batchIDs.isEmpty ? "Open" : "Show \(savedCount) in \(destination ?? "Inbox")"
    }

    func savedMessage(destination: String?) -> String {
        if reused { return "Already saved" }
        if savedCount > 1 { return "\(savedCount) saved to \(self.destination ?? "Inbox")" }
        return "Saved to \(destination ?? "Inbox")"
    }

    static func detail(for capture: Capture) -> String? {
        guard capture.kind == "note" else { return nil }
        var words = 0
        for line in capture.body.split(whereSeparator: \.isNewline) {
            guard InlineNoteImage.width(for: String(line)) == nil else { continue }
            line.enumerateSubstrings(in: line.startIndex..<line.endIndex, options: [.byWords, .substringNotRequired]) { _, _, _, _ in
                words += 1
            }
        }
        return words == 1 ? "Note · 1 word" : "Note · \(words) words"
    }
}

@MainActor
final class CaptureReceiptSession: ObservableObject {
    enum Input: Equatable {
        case pin, tags([String]), space(String), newSpace(String), reminder(Date), note(String), rename(String)

        static func parse(_ text: String, spaces: [LibraryModel.SpaceAppearance], now: Date = .now) -> Self? {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            if text.caseInsensitiveCompare("pin") == .orderedSame { return .pin }
            let words = text.split(whereSeparator: \.isWhitespace)
            if words.allSatisfy({ $0.first == "#" && $0.count > 1 }) {
                return .tags(words.map { String($0.dropFirst()) })
            }
            let matches = spaces.filter { $0.name.caseInsensitiveCompare(text) == .orderedSame }
            if !matches.isEmpty {
                return matches.count == 1 ? .space(matches[0].selector) : nil
            }
            if let reminder = LaterPreset.choices(now: now).first(where: {
                $0.title.caseInsensitiveCompare(text) == .orderedSame
            }) { return .reminder(reminder.date) }
            if let relative = relativeReminder(text, now: now) { return .reminder(relative) }
            return .note(text)
        }

        private static func relativeReminder(_ text: String, now: Date) -> Date? {
            let parts = text.lowercased().split(whereSeparator: \.isWhitespace)
            if parts.count == 3, parts[0] == "in", let amount = Int(parts[1]), (1...365).contains(amount) {
                let components: [Substring: Calendar.Component] = [
                    "minute": .minute, "minutes": .minute, "hour": .hour, "hours": .hour,
                    "day": .day, "days": .day, "week": .weekOfYear, "weeks": .weekOfYear
                ]
                if let unit = components[parts[2]] {
                    return Calendar.current.date(byAdding: unit, value: amount, to: now)
                }
            }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
                  let result = detector.firstMatch(in: text, range: range), result.range == range,
                  let date = result.date, date > now else { return nil }
            return date
        }
    }

    let receipt: CaptureReceipt
    let model: LibraryModel
    @Published private(set) var busy = false
    @Published private(set) var inTrash = false
    @Published private(set) var destination: String?
    @Published private(set) var destinationSpace: String?
    @Published private(set) var isPinned: Bool
    @Published private(set) var title: String
    @Published private(set) var editingTitle = false
    @Published var titleDraft = ""
    @Published private(set) var canUndo = false
    @Published private(set) var failure: String?
    private var undoPatches: [[String: Any]] = []
    private var active = true

    init(_ receipt: CaptureReceipt, model: LibraryModel) {
        self.receipt = receipt
        self.model = model
        destination = receipt.destination
        destinationSpace = receipt.destinationSpace
        isPinned = receipt.pinned
        title = receipt.title
    }

    var isCurrentLibrary: Bool { model.vault == receipt.vault && model.spaceDragLibrary == receipt.library }
    var canRename: Bool { receipt.batchIDs.isEmpty && !busy && !inTrash && isCurrentLibrary }

    func startRename() -> Bool {
        guard canRename, !editingTitle else { return false }
        failure = nil
        titleDraft = title
        editingTitle = true
        return true
    }

    func endRename() {
        editingTitle = false
        titleDraft = ""
        failure = nil
    }

    func close() { active = false }

    func apply(_ input: Input) async -> Bool {
        if case .rename = input, !canRename { return false }
        return await run {
            let captures = try await read()
            guard captures.allSatisfy({ !$0.trashed }) else { throw LibraryFailure("A capture is in Trash.") }
            let pin = !captures.allSatisfy(\.favorite)
            let edits: [([String: Any], [String: Any])] = try captures.map { capture in
                switch input {
                case .pin:
                    return (["favorite": pin], ["favorite": capture.favorite])
                case .tags(let tags):
                    return (["add_tags": tags], ["tags": capture.tags])
                case .space(let id), .newSpace(let id):
                    var fields: [String: Any] = ["add_spaces": [id]]
                    if case .newSpace = input { fields["create_spaces"] = true }
                    if capture.inbox { fields["triage"] = "archive"; fields["due_at"] = NSNull() }
                    return (fields, ["spaces": capture.space_ids ?? [], "triage": capture.triage,
                                     "due_at": capture.due_at as Any? ?? NSNull()])
                case .reminder(let date):
                    guard date > .now else { throw LibraryFailure("Choose a future reminder.") }
                    return (["triage": "later", "due_at": Int(date.timeIntervalSince1970)],
                            ["triage": capture.triage, "due_at": capture.due_at as Any? ?? NSNull()])
                case .note(let text):
                    return (["user_note": text], ["user_note": capture.user_note as Any? ?? NSNull()])
                case .rename(let name):
                    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty, name.utf8.count <= 4096,
                          name.rangeOfCharacter(from: CharacterSet.controlCharacters.union(.newlines)) == nil else {
                        throw LibraryFailure("Enter a title between 1 and 4096 bytes on one line.")
                    }
                    guard capture.title == title else { throw LibraryFailure("The title changed. Reopen the capture to edit the current title.") }
                    return (["title": name], ["title": capture.title])
                }
            }
            try await update(zip(captures, edits).map { try patch($1.0, for: $0) }, undo: edits.map { $0.1 })
        }
    }

    func trash() async -> Bool {
        await run {
            guard !receipt.reused else { return }
            let captures = try await read().filter { !$0.trashed }
            guard !captures.isEmpty else { return }
            try await update(captures.map { try patch(["trashed": true], for: $0) },
                             undo: captures.map { _ in ["trashed": false] })
        }
    }

    func undo() async -> Bool {
        await run {
            guard !undoPatches.isEmpty else { return }
            let captures = try await read()
            let versions = Dictionary(uniqueKeysWithValues: captures.compactMap { capture in
                capture.version.map { (capture.id, $0) }
            })
            guard undoPatches.allSatisfy({ entry in
                guard let id = entry["id"] as? String, let version = versions[id] else { return false }
                return version == entry["if_version"] as? Int
            }) else {
                undoPatches = []
                canUndo = false
                throw LibraryFailure("The capture changed after this action. Review it in the library.")
            }
            try await update(undoPatches, undo: [])
        }
    }

    private func read() async throws -> [Capture] {
        let ids = receipt.batchIDs.isEmpty ? [receipt.captureID] : receipt.batchIDs
        let data = try await VaultRPC.call("read_batch", ["ids": ids, "include_context": true], vault: receipt.vault)
        return try JSONDecoder().decode([Capture].self, from: data)
    }

    private func patch(_ changes: [String: Any], for capture: Capture) throws -> [String: Any] {
        guard isCurrentLibrary, let version = capture.version else { throw LibraryFailure("The active library changed.") }
        var args = changes
        args["id"] = capture.id
        args["if_version"] = version
        return args
    }

    private func update(_ patches: [[String: Any]], undo: [[String: Any]]) async throws {
        guard active, isCurrentLibrary else { throw CancellationError() }
        let data = try await VaultRPC.call("receipt_update_batch", ["patches": patches], vault: receipt.vault)
        let updated = try JSONDecoder().decode([Capture].self, from: data)
        guard active, isCurrentLibrary else { return }
        if let first = updated.first {
            title = first.title
            destination = first.triage == "later" ? "Later" : first.space
            destinationSpace = first.triage == "later" ? nil : first.space_ids?.first
        }
        isPinned = updated.allSatisfy(\.favorite)
        inTrash = updated.allSatisfy(\.trashed)
        undoPatches = try zip(updated, undo).map { try patch($1, for: $0) }
        canUndo = !undoPatches.isEmpty
        if isCurrentLibrary { model.refresh() }
    }

    private func run(_ action: () async throws -> Void) async -> Bool {
        guard active, isCurrentLibrary, !busy else { return false }
        busy = true
        failure = nil
        defer { busy = false }
        do {
            try await action()
            return true
        } catch is CancellationError {
            return false
        } catch {
            failure = error.localizedDescription
            return false
        }
    }
}

@MainActor
final class CaptureReceiptController {
    private var panel: GlobalCapturePanel?
    private var presented: UUID?
    private var session: CaptureReceiptSession?

    func show(_ receipt: CaptureReceipt, model: LibraryModel, open: @escaping () -> Void) {
        dismiss()
        let presentation = UUID()
        presented = presentation
        let panel = GlobalCapturePanel(content: NSView(), isDraft: true)
        panel.title = "Capture Saved"
        panel.setContentSize(NSSize(width: 430, height: 188))
        panel.onDismiss = { [weak self] in self?.dismiss() }
        let session = CaptureReceiptSession(receipt, model: model)
        self.session = session
        panel.onEscape = {
            guard session.editingTitle else { return false }
            if !session.busy { session.endRename() }
            return true
        }
        panel.onUpArrow = { session.startRename() }
        panel.contentView = NSHostingView(rootView: CaptureReceiptView(
            session: session, close: { [weak self] in
                if self?.presented == presentation { self?.dismiss() }
            }, open: { [weak self] in
                guard self?.presented == presentation, session.isCurrentLibrary, !session.inTrash else { return }
                if receipt.batchIDs.isEmpty { model.incomingID = receipt.captureID }
                else {
                    model.incomingReceipt = ReceiptSelection(ids: receipt.batchIDs, library: receipt.library,
                                                             destination: session.destination, space: session.destinationSpace)
                }
                self?.dismiss()
                open()
            }))
        self.panel = panel
        panel.center()
        if receipt.persistent || NSApp.isActive { panel.makeKeyAndOrderFront(nil) }
        else { panel.orderFrontRegardless() }
    }

    func dismiss() {
        guard let panel else { return }
        self.panel = nil
        session?.close()
        session = nil
        presented = nil
        panel.onDismiss = nil
        panel.onEscape = nil
        panel.onUpArrow = nil
        panel.close()
        panel.contentView = nil
    }
}

struct ReceiptSelection: Equatable {
    let ids: [String]
    let library: UUID
    let destination: String?
    let space: String?
}

private struct CaptureReceiptView: View {
    @ObservedObject var session: CaptureReceiptSession
    let close: () -> Void
    let open: () -> Void
    @FocusState private var inputFocused: Bool
    @FocusState private var titleFocused: Bool
    @State private var input = ""
    @State private var hovered = false
    @State private var newSpace = false
    @State private var inputError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if session.inTrash {
                    Label("Moved to Trash", systemImage: "trash")
                } else {
                    Label(session.receipt.savedMessage(destination: session.destination), systemImage: "checkmark.circle")
                }
                Spacer()
                Button(session.receipt.openTitle(destination: session.destination), systemImage: "arrow.up.right", action: open)
                    .labelStyle(.titleAndIcon)
                    .keyboardShortcut("o")
                    .disabled(session.inTrash)
                Button("Dismiss", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(.cancelAction)
            }
            .font(.headline)
            HStack {
                if session.editingTitle {
                    TextField("Capture title", text: $session.titleDraft)
                        .focused($titleFocused)
                        .onSubmit(saveTitle)
                } else if session.canRename {
                    Button { _ = session.startRename() } label: { Text(session.title).lineLimit(1) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Rename capture: \(session.title)")
                        .help("Rename capture (↑)")
                } else {
                    Text(session.title).lineLimit(1)
                }
                Spacer(minLength: 8)
                if let detail = session.receipt.detail { Text(detail).fixedSize() }
            }
            .foregroundStyle(.secondary)
            if !session.inTrash {
                TextField(newSpace ? "New Space name" : "Space, note or tag", text: $input)
                    .focused($inputFocused)
                    .disabled(session.editingTitle)
                    .onChange(of: input) { _, _ in inputError = nil }
                    .onSubmit(submit)
                HStack {
                    Menu("File in Space", systemImage: "folder") {
                        Button("New Space…") { newSpace = true; input = ""; inputFocused = true }
                        ForEach(session.model.spaceRows, id: \.selector) { space in
                            Button(session.model.spaceMenuLabel(space)) { apply(.space(space.selector)) }
                        }
                    }
                    Button(session.isPinned ? "Unpin" : "Pin", systemImage: session.isPinned ? "bookmark.fill" : "bookmark") { apply(.pin) }
                    Menu("Remind…", systemImage: "clock") {
                        ForEach(LaterPreset.choices(), id: \.key) { later in
                            Button(later.title) { apply(.reminder(later.date)) }
                        }
                    }
                    Spacer()
                    if session.canUndo {
                        Button("Undo", action: undo).keyboardShortcut("z")
                    }
                    if !session.receipt.reused {
                        Button("Move to Trash", systemImage: "trash", role: .destructive) { Task { _ = await session.trash() } }
                            .keyboardShortcut(.delete, modifiers: .command)
                    }
                }
                .labelStyle(.iconOnly)
                .disabled(session.editingTitle)
            } else {
                Button("Put Back", action: undo).keyboardShortcut("z")
            }
            if let failure = inputError ?? session.failure { Text(failure).foregroundStyle(.red).font(.callout) }
        }
        .padding(16)
        .frame(width: 430)
        .disabled(session.busy)
        .onAppear { inputFocused = session.receipt.persistent }
        .onChange(of: session.editingTitle) { _, editing in
            if editing {
                inputFocused = false
                titleFocused = true
            } else {
                titleFocused = false
                inputFocused = true
            }
        }
        .onHover { hovered = $0 }
        .task(id: autoClose) {
            guard autoClose else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { close() }
        }
    }

    private var autoClose: Bool {
        !session.receipt.persistent && !hovered && !inputFocused && !session.editingTitle && !session.canUndo && !session.busy && session.failure == nil
    }

    private func saveTitle() {
        Task {
            if await session.apply(.rename(session.titleDraft)) { session.endRename() }
        }
    }

    private func submit() {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { close(); return }
        if newSpace { apply(.newSpace(name)); return }
        guard let action = CaptureReceiptSession.Input.parse(name, spaces: session.model.spaceRows) else {
            inputError = "More than one Space has that name. Choose one in File in Space."
            return
        }
        apply(action)
    }

    private func apply(_ action: CaptureReceiptSession.Input) {
        Task {
            if await session.apply(action) {
                input = ""
                newSpace = false
            }
        }
    }

    private func undo() { Task { _ = await session.undo() } }
}
