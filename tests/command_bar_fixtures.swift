import Foundation

@main
struct CommandBarFixtures {
    static func main() {
        let defaults = LibraryCommand.matches("").map(\.action)
        precondition(defaults == [
            .kind("note"), .kind("quote"), .kind("color"), .kind("link"), .youtube,
            .note, .link, .media, .screenshot, .mediaWidget
        ] + LibraryCommand.destinations.map(LibraryCommand.go))
        precondition(LibraryCommand.matches("  STAR ").map(\.action) == [
            .search("STAR"), .go("Starred"), .pinned, .space
        ])
        for (id, title, _) in LibraryCommand.settingsSections.flatMap(\.1) {
            precondition(LibraryCommand.matches(title + " settings").contains { $0.action == .settings(id) })
        }
        for query in ["Codex", "Claude Code", "Antigravity", "Gemini CLI", "OpenCode", "Hermes", "Custom"] {
            precondition(LibraryCommand.matches(query).contains { $0.action == .settings("acp") })
            precondition(LibraryCommand.matchesSetting(query, id: "providers", title: "Providers"))
        }
        precondition(LibraryCommand.matches("external clients").contains { $0.action == .settings("mcp") })
        precondition(LibraryCommand.matches("open media").map(\.action) == [
            .search("open media"), .mediaWidget
        ])
        precondition(LibraryCommand.matches("unmatched words").map(\.action) == [.search("unmatched words")])
        precondition(LibraryCommand.move(from: 0, by: -1, count: 3) == 0)
        precondition(LibraryCommand.move(from: 0, by: 1, count: 3) == 1)
        precondition(LibraryCommand.move(from: 2, by: 1, count: 3) == 2)
        precondition(LibraryCommand.move(from: 0, by: 1, count: 0) == nil)
    }
}
