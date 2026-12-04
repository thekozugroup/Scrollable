import Foundation

struct NoteBlockCommand {
    let title: String
    let symbol: String
    let prefix: String
    var suffix = ""

    static let all: [Self] = [
        .init(title: "Text", symbol: "text.alignleft", prefix: ""),
        .init(title: "Heading 1", symbol: "textformat.size.larger", prefix: "# "),
        .init(title: "Heading 2", symbol: "textformat.size", prefix: "## "),
        .init(title: "Heading 3", symbol: "textformat.size.smaller", prefix: "### "),
        .init(title: "Bullet list", symbol: "list.bullet", prefix: "- "),
        .init(title: "Numbered list", symbol: "list.number", prefix: "1. "),
        .init(title: "Task list", symbol: "checklist", prefix: "- [ ] "),
        .init(title: "Quote", symbol: "text.quote", prefix: "> "),
        .init(title: "Code block", symbol: "chevron.left.forwardslash.chevron.right", prefix: "```\n", suffix: "\n```"),
        .init(title: "Divider", symbol: "minus", prefix: "---\n\n"),
    ]
}

struct NoteSlashQuery: Equatable {
    let range: NSRange
    let search: String

    init?(source: String, selection: NSRange) {
        let text = source as NSString
        guard selection.length == 0, selection.location > 0, selection.location <= text.length else { return nil }
        let line = text.lineRange(for: NSRange(location: selection.location - 1, length: 0))
        guard selection.location - line.location <= 32 else { return nil }
        range = NSRange(location: line.location, length: selection.location - line.location)
        let prefix = text.substring(with: range)
        guard prefix.first == "/", !prefix.dropFirst().contains("/") else { return nil }
        search = prefix.dropFirst().trimmingCharacters(in: .whitespaces)
    }

    var commands: [NoteBlockCommand] {
        NoteBlockCommand.all.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
    }
}
