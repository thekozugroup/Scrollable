import Foundation

/// Keep the user's questions and final answers on this Mac, outside the shared vault.
struct ChatHistory {
    struct Turn: Codable {
        let question: String
        let answer: String
        let label: String
        let context: String
    }

    struct Conversation: Codable, Identifiable {
        var id = UUID()
        var updated = Date.now
        let agent: String
        var sessionID: String?
        var turns: [Turn] = []

        var title: String {
            String((turns.first?.question ?? "New chat").split(whereSeparator: \.isNewline)
                .joined(separator: " ").prefix(100))
        }

        // Adapters without session loading get a bounded excerpt on the first follow-up.
        var recap: String {
            var recent: [Turn] = []
            var remaining = 24_000
            for turn in turns.reversed() {
                let size = turn.question.count + turn.answer.count + turn.context.count
                if size > remaining {
                    if recent.isEmpty {
                        recent.append(Turn(question: String(turn.question.prefix(4000)),
                                           answer: String(turn.answer.suffix(16000)),
                                           label: turn.label, context: String(turn.context.prefix(4000))))
                    }
                    break
                }
                recent.append(turn)
                remaining -= size
            }
            guard let data = try? JSONEncoder().encode(Array(recent.reversed())) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }
    }

    static let root = URL.applicationSupportDirectory.appendingPathComponent("Scrollable/Chat History")
    let directory: URL

    init(vault: URL, root: URL = Self.root) {
        directory = root.appendingPathComponent(WidgetSnapshot.vaultToken(for: vault), isDirectory: true)
    }

    private func file(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }

    func save(_ chat: Conversation) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(chat).write(to: file(chat.id), options: .atomic)
    }

    func conversations() throws -> [Conversation] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        return files.compactMap { url -> Conversation? in
            guard url.pathExtension == "json",
                  let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let data = try? Data(contentsOf: url),
                  let chat = try? JSONDecoder().decode(Conversation.self, from: data),
                  file(chat.id).lastPathComponent == url.lastPathComponent, !chat.turns.isEmpty else { return nil }
            return chat
        }.sorted { $0.updated > $1.updated }
    }

    func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: file(id))
    }
}
