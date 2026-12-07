import Foundation

struct CaptureMarkdown {
    let vault: URL

    private func captures(_ ids: [String]) async throws -> [Capture] {
        try Task.checkCancellation()
        let data = try await VaultRPC.call("read_batch", ["ids": ids, "include_context": true], vault: vault)
        let decoded = try JSONDecoder().decode([Capture].self, from: data)
        let byID = Dictionary(decoded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return try ids.map { id in
            guard let capture = byID[id] else { throw LibraryFailure("Capture \(id) is no longer available.") }
            return capture
        }
    }

    func render(_ ids: [String]) async throws -> String {
        var parts = [Self.header]
        for batch in Self.batches(ids) {
            let captures = try await captures(batch)
            parts.append(captures.map { Self.markdown($0) }.joined(separator: "\n\n---\n\n"))
        }
        return parts.joined(separator: "\n\n")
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

    private static func openURI(_ capture: Capture) -> String {
        let id = capture.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? capture.id
        return "scrollable://open/\(id)"
    }

    private static func markdown(_ capture: Capture) -> String {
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
        let names = attachments(capture).map {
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

}
