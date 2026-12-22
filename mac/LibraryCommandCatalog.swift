import Foundation

enum LibraryCommand: Equatable {
    case search(String), kind(String), youtube, pinned
    case note, link, media, screenshot, mediaWidget
    case go(String), settings(String), space

    struct Entry: Identifiable {
        let title: String
        let icon: String
        let action: LibraryCommand
        var keywords = ""
        var id: String { title }
    }

    static let settingsSections = [
        ("", [("general", "General", "gearshape"), ("appearance", "Appearance", "circle.lefthalf.filled")]),
        ("CAPTURE", [("capture", "Capture", "square.and.arrow.down"), ("shortcuts", "Shortcuts", "command")]),
        ("AI", [("providers", "Providers", "point.3.connected.trianglepath.dotted")]),
        ("DATA", [("sync", "Sync", "arrow.triangle.2.circlepath"), ("backup", "Backup", "clock.arrow.circlepath"), ("data", "Data", "externaldrive")])
    ]

    static let destinations = ["Library", "Starred", "Tags", "Trash", "Spaces"]

    private static let providerCommands: [Entry] = [
        Entry(title: "Agent connection settings", icon: "terminal", action: .settings("acp"),
              keywords: "ACP agents adapter chat Codex Claude Code Antigravity agy Gemini CLI OpenCode Hermes Custom"),
        Entry(title: "Library MCP settings", icon: "point.3.connected.trianglepath.dotted", action: .settings("mcp"),
              keywords: "connect AI agents external clients model context protocol"),
        Entry(title: "AI tagging settings", icon: "tag", action: .settings("ai-tagging"),
              keywords: "provider vision model API key"),
        Entry(title: "Semantic search settings", icon: "magnifyingglass", action: .settings("experiments"),
              keywords: "experiments search by meaning embedding model similarity threshold")
    ]

    static func matchesSetting(_ query: String, id: String, title: String) -> Bool {
        let terms = query.split(whereSeparator: \.isWhitespace)
        let searchTexts = id == "providers" ? providerCommands.map { $0.title + " " + $0.keywords } : []
        return terms.isEmpty || (searchTexts + [title]).contains { text in
            terms.allSatisfy { text.localizedCaseInsensitiveContains(String($0)) }
        }
    }

    static func matches(_ query: String) -> [Entry] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let types = [
            Entry(title: "Note", icon: "note.text", action: .kind("note")),
            Entry(title: "Quote", icon: "quote.opening", action: .kind("quote")),
            Entry(title: "Color", icon: "eyedropper", action: .kind("color")),
            Entry(title: "Link", icon: "link", action: .kind("link")),
            Entry(title: "YouTube", icon: "play.rectangle", action: .youtube, keywords: "source video")
        ]
        let capture = [
            Entry(title: "New note", icon: "square.and.pencil", action: .note),
            Entry(title: "Save link", icon: "link.badge.plus", action: .link),
            Entry(title: "Add media", icon: "photo.on.rectangle", action: .media, keywords: "import files"),
            Entry(title: "Screenshot", icon: "camera.viewfinder", action: .screenshot),
            Entry(title: "Open media widget", icon: "photo.stack", action: .mediaWidget)
        ]
        let navigation = destinations.map { Entry(title: "Go to \($0)", icon: "arrow.right", action: .go($0)) }
        let defaults = types + capture + navigation
        guard !text.isEmpty else { return defaults }

        let extras = [
            Entry(title: "Pinned filter", icon: "pin", action: .pinned, keywords: "star starred favorite"),
        ] + settingsSections.flatMap(\.1).map { (id, title, icon) in
            Entry(title: title + " settings", icon: icon, action: .settings(id))
        } + providerCommands + [
            Entry(title: "Create space", icon: "folder.badge.plus", action: .space, keywords: "start new")
        ]
        let terms = text.split(whereSeparator: \.isWhitespace)
        let commands = (defaults + extras).filter { entry in
            let haystack = entry.title + " " + entry.keywords
            return terms.allSatisfy { haystack.localizedCaseInsensitiveContains(String($0)) }
        }
        return [Entry(title: "Search for “\(text)”", icon: "magnifyingglass", action: .search(text))] + commands
    }

    static func move(from index: Int, by step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(count - 1, max(0, index + step))
    }
}
