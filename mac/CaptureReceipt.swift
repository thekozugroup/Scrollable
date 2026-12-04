import AppKit
import SwiftUI

struct CaptureReceipt: Equatable {
    let captureID: String
    let title: String
    let detail: String?
    let destination: String?
    let vault: URL
    let library: UUID
    let persistent: Bool
    let reused: Bool
    let pinned: Bool

    static func detail(for capture: Capture) -> String? {
        guard capture.kind == "note" else { return nil }
        var words = 0
        capture.body.enumerateSubstrings(in: capture.body.startIndex..<capture.body.endIndex, options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            words += 1
        }
        return words == 1 ? "Note · 1 word" : "Note · \(words) words"
    }
}

@MainActor
final class CaptureReceiptSession: ObservableObject {
    enum Input: Equatable {
        case pin, tags([String]), space(String), newSpace(String), reminder(Date), note(String)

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
    @Published private(set) var isPinned: Bool
    @Published private(set) var canUndo = false
    @Published private(set) var failure: String?
    private var undoFields: [String: Any]?
    private var undoVersion: Int?
    private var active = true

    init(_ receipt: CaptureReceipt, model: LibraryModel) {
        self.receipt = receipt
        self.model = model
        destination = receipt.destination
        isPinned = receipt.pinned
    }

    var isCurrentLibrary: Bool { model.vault == receipt.vault && model.spaceDragLibrary == receipt.library }

    func close() { active = false }

    func apply(_ input: Input) async -> Bool {
        await run {
            let capture = try await read()
            guard !capture.trashed else { throw LibraryFailure("This capture is in Trash.") }
            switch input {
            case .pin:
                try await update(["favorite": !capture.favorite], undo: ["favorite": capture.favorite], capture: capture)
            case .tags(let tags):
                try await update(["add_tags": tags], undo: ["tags": capture.tags], capture: capture)
            case .space(let id), .newSpace(let id):
                var changes: [String: Any] = ["add_spaces": [id]]
                if case .newSpace = input { changes["create_spaces"] = true }
                if capture.inbox {
                    changes["triage"] = "archive"
                    changes["due_at"] = NSNull()
                }
                try await update(changes, undo: ["spaces": capture.space_ids ?? [], "triage": capture.triage,
                                                 "due_at": capture.due_at as Any? ?? NSNull()], capture: capture)
            case .reminder(let date):
                guard date > .now else { throw LibraryFailure("Choose a future reminder.") }
                try await update(["triage": "later", "due_at": Int(date.timeIntervalSince1970)],
                                 undo: ["triage": capture.triage, "due_at": capture.due_at as Any? ?? NSNull()],
                                 capture: capture)
            case .note(let text):
                try await update(["user_note": text],
                                 undo: ["user_note": capture.user_note as Any? ?? NSNull()], capture: capture)
            }
        }
    }

    func trash() async -> Bool {
        await run {
            let capture = try await read()
            guard !receipt.reused, !capture.trashed else { return }
            try await update(["trashed": true], undo: ["trashed": false], capture: capture)
        }
    }

    func undo() async -> Bool {
        await run {
            guard let fields = undoFields, let version = undoVersion else { return }
            let capture = try await read()
            guard capture.version == version else {
                undoFields = nil
                canUndo = false
                throw LibraryFailure("The capture changed after this action. Review it in the library.")
            }
            try await update(fields, undo: nil, capture: capture)
        }
    }

    private func read() async throws -> Capture {
        let data = try await VaultRPC.call("agent_read", ["id": receipt.captureID], vault: receipt.vault)
        return try JSONDecoder().decode(Capture.self, from: data)
    }

    private func update(_ changes: [String: Any], undo: [String: Any]?, capture: Capture) async throws {
        guard active else { throw CancellationError() }
        guard isCurrentLibrary, let version = capture.version else { throw LibraryFailure("The active library changed.") }
        var args = changes
        args["id"] = capture.id
        args["if_version"] = version
        let data = try await VaultRPC.call("receipt_update", args, vault: receipt.vault)
        let updated = try JSONDecoder().decode(Capture.self, from: data)
        destination = updated.triage == "later" ? "Later" : updated.space
        isPinned = updated.favorite
        inTrash = updated.trashed
        undoFields = undo
        undoVersion = updated.version
        canUndo = undo != nil && undoVersion != nil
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
        panel.contentView = NSHostingView(rootView: CaptureReceiptView(
            session: session, close: { [weak self] in
                if self?.presented == presentation { self?.dismiss() }
            }, open: { [weak self] in
                guard self?.presented == presentation, session.isCurrentLibrary, !session.inTrash else { return }
                model.incomingID = receipt.captureID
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
        panel.close()
        panel.contentView = nil
    }
}

private struct CaptureReceiptView: View {
    @ObservedObject var session: CaptureReceiptSession
    let close: () -> Void
    let open: () -> Void
    @FocusState private var inputFocused: Bool
    @State private var input = ""
    @State private var hovered = false
    @State private var newSpace = false
    @State private var inputError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if session.inTrash {
                    Label("Moved to Trash", systemImage: "trash")
                } else if session.receipt.reused {
                    Label("Already saved", systemImage: "checkmark.circle")
                } else {
                    Label("Saved to " + (session.destination ?? "Inbox"), systemImage: "checkmark.circle")
                }
                Spacer()
                Button("Open", systemImage: "arrow.up.right", action: open)
                    .labelStyle(.titleAndIcon)
                    .keyboardShortcut("o")
                    .disabled(session.inTrash)
                Button("Dismiss", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(.cancelAction)
            }
            .font(.headline)
            HStack {
                Text(session.receipt.title).lineLimit(1)
                Spacer(minLength: 8)
                if let detail = session.receipt.detail { Text(detail).fixedSize() }
            }
            .foregroundStyle(.secondary)
            if !session.inTrash {
                TextField(newSpace ? "New Space name" : "Space, note or tag", text: $input)
                    .focused($inputFocused)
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
            } else {
                Button("Put Back", action: undo).keyboardShortcut("z")
            }
            if let failure = inputError ?? session.failure { Text(failure).foregroundStyle(.red).font(.callout) }
        }
        .padding(16)
        .frame(width: 430)
        .disabled(session.busy)
        .onAppear { inputFocused = session.receipt.persistent }
        .onHover { hovered = $0 }
        .task(id: autoClose) {
            guard autoClose else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { close() }
        }
    }

    private var autoClose: Bool {
        !session.receipt.persistent && !hovered && !inputFocused && !session.canUndo && !session.busy && session.failure == nil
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
