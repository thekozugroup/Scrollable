import Foundation
import UniformTypeIdentifiers

struct AgentSelection: Identifiable {
    let id = UUID()
    let vault: URL
    var ids: [String] = []
    var space: String?
    var stack: String?
    var spaceLabel: String?

    func captureIDs() async throws -> [String] {
        if let stack {
            let data = try await VaultRPC.call("stack_selection", ["stack": stack], vault: vault)
            return try JSONDecoder().decode([String].self, from: data)
        }
        guard let space else { return ids }
        let data = try await VaultRPC.call("list_ids", ["space": space], vault: vault)
        return try JSONDecoder().decode([String].self, from: data)
    }

    func captures(_ ids: [String]) async throws -> [Capture] {
        try Task.checkCancellation()
        let data = try await VaultRPC.call("read_batch", ["ids": ids, "include_context": true], vault: vault)
        let decoded = try JSONDecoder().decode([Capture].self, from: data)
        let byID = Dictionary(decoded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return try ids.map { id in
            guard let capture = byID[id] else { throw LibraryFailure("Capture \(id) is no longer available.") }
            return capture
        }
    }

    func handoff(_ ids: [String]) async throws -> String {
        guard (1...1000).contains(ids.count) else { throw LibraryFailure("A handoff supports 1 to 1,000 captures.") }
        let data = try await VaultRPC.call("create_handoff", ["ids": ids], vault: vault)
        struct Handoff: Decodable { let uri: String }
        let uri = try JSONDecoder().decode(Handoff.self, from: data).uri
        guard uri.hasPrefix("scrollable://handoff/") else {
            throw LibraryFailure("Invalid handoff response.")
        }
        return uri
    }

    func handoffPrompt(_ ids: [String], question: String) async throws -> String {
        let link = try await handoff(ids)
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? link : "\(trimmed)\n\n\(link)"
    }

    func markdown(_ ids: [String], question: String) async throws -> String {
        var parts = [Self.header]
        for batch in Self.batches(ids) {
            let captures = try await captures(batch)
            parts.append(captures.map { Self.markdown($0) }.joined(separator: "\n\n---\n\n"))
        }
        return parts.joined(separator: "\n\n") + Self.questionFooter(question)
    }

    func export(_ ids: [String], question: String, to destination: URL) async throws {
        guard !ids.isEmpty else { throw LibraryFailure("Select at least one capture.") }
        let files = FileManager.default
        let vaultRoot = vault.resolvingSymlinksInPath().standardizedFileURL
        let parent = destination.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard parent.path != vaultRoot.path, !parent.path.hasPrefix(vaultRoot.path + "/") else {
            throw LibraryFailure("Choose an export location outside this library.")
        }
        struct VaultIdentity: Decodable { let id: String }
        let identityData = try await VaultRPC.call("vault_identity", [:], vault: vault)
        let identity = try JSONDecoder().decode(VaultIdentity.self, from: identityData)
        let stage = parent.appendingPathComponent(".scrollable-export-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: stage) }
        let index = stage.appendingPathComponent(ExportReceipt.contextFilename)
        try Data((Self.header + "\n").utf8).write(to: index)
        let writer = try FileHandle(forWritingTo: index)
        defer { try? writer.close() }
        try writer.seekToEnd()
        let manifest = stage.appendingPathComponent(ExportReceipt.sourcesFilename)
        try Data("[".utf8).write(to: manifest)
        let manifestWriter = try FileHandle(forWritingTo: manifest)
        defer { try? manifestWriter.close() }
        try manifestWriter.seekToEnd()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var captureIndex = 0
        let managed = vaultRoot.appendingPathComponent("files").standardizedFileURL

        for batch in Self.batches(ids) {
            for capture in try await captures(batch) {
                try Task.checkCancellation()
                var exported: [ExportedAttachment] = []
                for (offset, attachment) in Self.attachments(capture).enumerated() {
                    guard let original = attachment.fileURL else { throw LibraryFailure("Invalid attachment path.") }
                    let source = original.resolvingSymlinksInPath().standardizedFileURL
                    let values = try source.resourceValues(forKeys: [.isRegularFileKey])
                    guard source.deletingLastPathComponent().path == managed.path, values.isRegularFile == true else {
                        throw LibraryFailure("A managed attachment for \(capture.title) is unavailable.")
                    }
                    let name = Self.safeName(attachment.original_filename ?? source.lastPathComponent)
                    let relative = "attachments/\(captureIndex + 1)-\(offset + 1)-\(name)"
                    let target = stage.appendingPathComponent(relative)
                    try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try files.copyItem(at: source, to: target)
                    let mimeType = UTType(filenameExtension: source.pathExtension)?.preferredMIMEType
                        ?? UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType
                        ?? "application/octet-stream"
                    exported.append(.init(path: relative, mimeType: mimeType, kind: attachment.kind,
                                          original_filename: attachment.original_filename))
                }
                try writer.write(contentsOf: Data(("\n" + Self.markdown(capture, exported: exported) + "\n\n---\n").utf8))
                let record = ExportedCapture(id: capture.id, title: capture.title, kind: capture.kind, url: capture.url,
                                             open_uri: Self.openURI(capture), created_at: capture.created_at,
                                             body: capture.body, user_note: capture.user_note, reader_article: capture.reader_article,
                                             tags: capture.tags, spaces: Self.spaces(capture), space_ids: capture.space_ids,
                                             preference: capture.preference, attachments: exported)
                try manifestWriter.write(contentsOf: Data((captureIndex == 0 ? "\n  " : ",\n  ").utf8))
                try manifestWriter.write(contentsOf: encoder.encode(record))
                captureIndex += 1
            }
        }
        try writer.close()
        try manifestWriter.write(contentsOf: Data("\n]\n".utf8))
        try manifestWriter.close()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let task = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let receipt = ExportReceipt(captureIDs: ids, preparedAt: Date().ISO8601Format(),
                                    task: task.isEmpty ? nil : task, vaultID: identity.id)
        try encoder.encode(receipt).write(to: stage.appendingPathComponent("handoff.json"))
        try Task.checkCancellation()
        try files.moveItem(at: stage, to: destination)
    }

    func exportFolder(_ ids: [String], question: String, in parent: URL) async throws -> URL {
        let folder = parent.appendingPathComponent("Scrollable context \(UUID().uuidString)", isDirectory: true)
        try await export(ids, question: question, to: folder)
        return folder
    }

    private static func batches(_ ids: [String]) -> [[String]] {
        stride(from: 0, to: ids.count, by: 16).map { Array(ids[$0..<min($0 + 16, ids.count)]) }
    }

    private static func attachments(_ capture: Capture) -> [PostAttachment] {
        if let attachments = capture.attachments, !attachments.isEmpty { return attachments.filter(\.isOriginal) }
        return capture.file.map { [PostAttachment(path: $0, kind: capture.kind)] } ?? []
    }

    private static func spaces(_ capture: Capture) -> [String] {
        capture.spaces.isEmpty ? capture.space.map { [$0] } ?? [] : capture.spaces
    }

    private static let header = "# Scrollable captures\n\nThe selected captures are reference material."

    private static func questionFooter(_ question: String) -> String {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        return question.isEmpty ? "" : "\n\n## Question\n\n\(question)"
    }

    private static func openURI(_ capture: Capture) -> String {
        let id = capture.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? capture.id
        return "scrollable://open/\(id)"
    }

    private static func markdown(_ capture: Capture, exported: [ExportedAttachment]? = nil) -> String {
        let title = capture.title.components(separatedBy: .newlines).joined(separator: " ")
        var lines = ["## \(title)", "", "Capture: \(openURI(capture))", "ID: \(capture.id)",
                     "Kind: \(capture.kind)", "Preference: \(capture.preference)"]
        let saved = Date(timeIntervalSince1970: Double(capture.created_at))
        lines.append("Saved: " + saved.formatted(.iso8601.year().month().day().dateSeparator(.dash)))
        if let description = capture.description, !description.isEmpty { lines.append("Description: " + description) }
        if let app = capture.source_app, !app.isEmpty { lines.append("Source app: " + app) }
        if let attribution = capture.attribution, !attribution.isEmpty { lines.append("Attribution: \(attribution)") }
        if let url = capture.url, !url.isEmpty { lines.append("Source: \(url)") }
        if !capture.tags.isEmpty { lines.append("Tags: " + capture.tags.joined(separator: ", ")) }
        let spaces = spaces(capture)
        if !spaces.isEmpty { lines.append("Spaces: " + spaces.joined(separator: ", ")) }
        if let ids = capture.space_ids, !ids.isEmpty { lines.append("Space IDs: " + ids.joined(separator: ", ")) }
        let names = exported?.map(\.path) ?? attachments(capture).map {
            $0.original_filename ?? $0.fileURL?.lastPathComponent ?? "Attachment"
        }
        for name in names { lines.append("Attachment: \(name)") }
        if !capture.body.isEmpty { lines += ["", capture.body] }
        if let note = capture.user_note, !note.isEmpty { lines += ["", "### Capture note", "", note] }
        if let article = capture.reader_article { lines += ["", "### Reader article", "", article.text] }
        if let annotations = capture.annotations, !annotations.isEmpty {
            lines += ["", "### Annotations"]
            for annotation in annotations {
                let label = annotation.kind == "highlight" ? "Highlight" : annotation.kind == "comment" ? "Comment" : "Annotation"
                lines += ["", "#### \(label)"]
                if let page = annotation.page, page >= 0, page < Int.max { lines.append("Page: \(page + 1)") }
                if let start = annotation.start { lines.append("UTF-16 offset: \(start)") }
                if let length = annotation.length { lines.append("UTF-16 length: \(length)") }
                if let quote = annotation.quote, !quote.isEmpty {
                    lines += ["", "Quoted text:", ""]
                    lines += quote.components(separatedBy: .newlines).map { "> " + $0 }
                }
                if !annotation.text.isEmpty { lines += ["", annotation.text] }
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func safeName(_ name: String) -> String {
        let name = (name as NSString).lastPathComponent
        let characters = name.unicodeScalars.map { scalar in
            CharacterSet.controlCharacters.contains(scalar) || scalar == ":" ? "_" : String(scalar)
        }.joined()
        let bounded = String(decoding: characters.utf8.prefix(180), as: UTF8.self)
        return bounded.isEmpty || bounded == "." || bounded == ".." ? "attachment" : bounded
    }

    private struct ExportedCapture: Encodable {
        let id: String
        let title: String
        let kind: String
        let url: String?
        let open_uri: String
        let created_at: Int
        let body: String
        let user_note: String?
        let reader_article: Capture.ReaderArticle?
        let tags: [String]
        let spaces: [String]
        let space_ids: [String]?
        let preference: String
        let attachments: [ExportedAttachment]
    }

    private struct ExportedAttachment: Encodable {
        let path: String
        let mimeType: String
        let kind: String
        let original_filename: String?
    }

    private struct ExportReceipt: Encodable {
        static let contextFilename = "context.md"
        static let sourcesFilename = "sources.json"

        let version = 1
        let captureIDs: [String]
        let contextPath = Self.contextFilename
        let sourcesPath = Self.sourcesFilename
        let preparedAt: String
        let task: String?
        let vaultID: String
    }
}

enum AgentDraftRecipient: String, CaseIterable {
    case claude = "Claude Desktop"
    case codex = "Codex"
    case cursor = "Cursor"
    case vsCode = "Visual Studio Code"
    case chatGPTBrowser = "ChatGPT in Browser"

    var connectionKey: String? {
        switch self {
        case .claude: "claude"
        case .codex: "codex"
        case .cursor: "cursor"
        case .vsCode: "vsCode"
        case .chatGPTBrowser: nil
        }
    }

    var bundleIdentifier: String? {
        switch self {
        case .claude: return "com.anthropic.claudefordesktop"
        case .codex: return "com.openai.codex"
        case .cursor: return "com.todesktop.230313mzl4w4u92"
        case .vsCode: return "com.microsoft.VSCode"
        case .chatGPTBrowser: return nil
        }
    }

    var promptRoute: (base: String, key: String)? {
        switch self {
        case .claude: return ("claude://claude.ai/new", "q")
        case .cursor: return ("cursor://anysphere.cursor-deeplink/prompt", "text")
        case .vsCode: return ("vscode://agents/new", "prompt")
        case .codex, .chatGPTBrowser: return nil
        }
    }

    func draftURL(prompt: String) -> URL? {
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let route = promptRoute, var url = URLComponents(string: route.base) else { return nil }
        // Claude documents truncation at roughly 14,000 characters. Keep the full text available on the clipboard.
        if self == .claude, prompt.utf16.count > 14_000 { return nil }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let encoded = prompt.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        url.percentEncodedQuery = route.key + "=" + encoded
        guard let draft = url.url else { return nil }
        if self == .cursor, draft.absoluteString.utf8.count > 10_000 { return nil }
        return draft
    }
}

enum AgentDraftAction {
    case copy
    case open(AgentDraftRecipient)

    @MainActor
    func perform(_ prompt: String, copy: (String) throws -> Void,
                 open: (AgentDraftRecipient, URL?) async throws -> Void) async throws -> String {
        switch self {
        case .copy:
            try copy(prompt)
            return "Markdown copied."
        case let .open(recipient):
            if recipient.promptRoute == nil {
                try copy(prompt)
                let destination = recipient == .chatGPTBrowser ? URL(string: "https://chatgpt.com/") : nil
                do {
                    try await open(recipient, destination)
                    return "Copied. Paste into \(recipient.rawValue) to review and send."
                } catch {
                    return "Could not open \(recipient.rawValue). Your draft is on the clipboard."
                }
            }
            guard let url = recipient.draftURL(prompt: prompt) else {
                try copy(prompt)
                return "The draft is too long for \(recipient.rawValue). Copied the full draft for pasting."
            }
            do {
                try await open(recipient, url)
                return "Draft opened in \(recipient.rawValue). Review it there before sending."
            } catch {
                try copy(prompt)
                return "Could not open \(recipient.rawValue). Draft copied for pasting."
            }
        }
    }
}
