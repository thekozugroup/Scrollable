import Foundation

enum LibraryCommand: Equatable {
    case search(String), kind(String), youtube, pinned
    case note, link, media, screenshot
    case go(String), settings(String), space

    struct Entry: Identifiable {
        let title: String
        let icon: String
        let action: LibraryCommand
        var keywords = ""
        /// Control labels inside a Settings destination. Settings search shows the one that matched.
        var features: [String] = []
        var id: String { title }
    }

    static let settingsSections = [
        ("", [("general", "General", "gearshape"), ("appearance", "Appearance", "circle.lefthalf.filled")]),
        ("CAPTURE", [("capture", "Capture", "square.and.arrow.down"), ("shortcuts", "Shortcuts", "command")]),
        ("AI", [("providers", "Providers", "point.3.connected.trianglepath.dotted")]),
        ("DATA", [("sync", "Sync", "arrow.triangle.2.circlepath"), ("backup", "Backup", "clock.arrow.circlepath"), ("data", "Data", "externaldrive")])
    ]

    static let destinations = ShortcutAction.destinations.map(\.title)

    private static let providerCommands: [Entry] = [
        Entry(title: "Agent connection settings", icon: "terminal", action: .settings("acp"),
              keywords: "ACP agents adapter chat Codex Claude Code Antigravity agy Gemini CLI OpenCode Hermes Custom",
              features: ["Chat agent (ACP)", "Custom ACP adapter", "Executable", "Arguments"]),
        Entry(title: "Library MCP settings", icon: "point.3.connected.trianglepath.dotted", action: .settings("mcp"),
              keywords: "connect AI agents external clients model context protocol",
              features: ["External MCP clients", "Test connection", "Manual setup", "Try a prompt", "Library access",
                         "Create captures and comments", "Organize", "Move to Trash", "Allow CLI and MCP search by meaning"]),
        Entry(title: "AI tagging settings", icon: "tag", action: .settings("ai-tagging"),
              keywords: "provider vision model API key",
              features: ["Capture tagging provider", "Vision model", "HTTPS endpoint", "Test connection",
                         "Tag new captures", "Save descriptions when blank", "Automatic tagging"]),
        Entry(title: "Semantic search settings", icon: "magnifyingglass", action: .settings("experiments"),
              keywords: "experiments search by meaning embedding model similarity threshold",
              features: ["Similar images", "EmbeddingGemma 2", "On-device search", "Search by meaning", "Use in library search", "Similarity threshold"])
    ]

    // Add a label here when a pane gains a control, so Settings search can find it.
    private static let paneFeatures: [String: [String]] = [
        "general": ["Menu bar", "Show Library count", "Check for updates", "Version", "Library folder", "Choose Library",
                    "Show in Finder", "Capture Highlights widget", "Show cover images in widget"],
        "appearance": ["Theme", "Light mode", "Dark mode", "Dock icon", "Space icons", "Folders", "Symbols", "Default layout",
                       "Grid", "Masonry", "Justified", "List density", "Compact", "Comfortable", "Card size", "Spacing",
                       "Show names", "Show names in Justified", "Show file type", "Link previews", "Default cover", "Screenshot", "Page image", "Show title",
                       "Download covers from other websites"],
        "capture": ["Imported file storage", "Keep Original", "High Quality", "Balanced", "Smaller", "Copy hint",
                    "Notch", "Floating popup", "Double-tap trigger", "Input Monitoring"],
        "shortcuts": ["Keyboard shortcuts", "Similarity Graph", "Restore app shortcuts", "Quick capture", "Spotlight search",
                      "Quick screenshot", "Quick note", "Quick link", "Quick media", "Create capture",
                      "Toggle sidebar", "Capture details", "Show similar", "Filters", "Layout and sorting"],
        "sync": ["This Mac", "iCloud", "Status", "Shared folder", "Sync Now"],
        "backup": ["Back up now", "Automatic backups", "Schedule", "Backup folder", "Interval", "Open Existing Backup"],
        "data": ["Import & export", "Import from CSV", "Export to CSV", "Import from Library Archive"]
    ]

    /// One result per pane or Providers subpage, in sidebar order.
    static func settingsResults(_ query: String) -> [(pane: String, entry: Entry, feature: String?)] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        func containsAllTerms(_ text: String) -> Bool {
            terms.allSatisfy { text.localizedCaseInsensitiveContains(String($0)) }
        }
        let destinations = settingsSections.flatMap(\.1).flatMap { id, title, icon in
            id == "providers"
                ? providerCommands
                : [Entry(title: title, icon: icon, action: .settings(id), features: paneFeatures[id] ?? [])]
        }
        return destinations.compactMap { entry in
            guard case let .settings(pane) = entry.action else { return nil }
            let group = providerCommands.contains { $0.action == entry.action } ? "Providers" : ""
            let searchText = ([group, entry.title, entry.keywords] + entry.features).joined(separator: " ")
            guard containsAllTerms(searchText) else { return nil }
            return (pane, entry, entry.features.first(where: containsAllTerms))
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
            Entry(title: "Add media", icon: "photo.on.rectangle", action: .media, keywords: "import files open media widget"),
            Entry(title: "Screenshot", icon: "camera.viewfinder", action: .screenshot)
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
