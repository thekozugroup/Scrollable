import AppKit
import SwiftUI

@main
struct DisplaySortFixtures {
    @MainActor
    static func main() async throws {
        precondition(ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] != nil)

        precondition(LibraryCardOpening.singleClick.opens(on: 1, modifiers: []))
        precondition(!LibraryCardOpening.singleClick.opens(on: 2, modifiers: []))
        precondition(!LibraryCardOpening.doubleClick.opens(on: 1, modifiers: []))
        precondition(LibraryCardOpening.doubleClick.opens(on: 2, modifiers: []))
        precondition(LibraryCardOpening.opensBeside(modifiers: [.option, .capsLock]))
        precondition(!LibraryCardOpening.opensBeside(modifiers: [.option, .command]))
        precondition(!LibraryCardOpening.opensBeside(modifiers: []))
        precondition(!LibraryCardOpening.fitsBeside(contentWidth: 749))
        precondition(LibraryCardOpening.fitsBeside(contentWidth: 750))
        precondition(LibraryWallGeometry.tilePercent(for: 155) == 100)
        precondition(LibraryWallGeometry.tilePercent(for: .nan) == 100)
        precondition(LibraryWallGeometry.tilePercent(for: LibraryWallGeometry.tileSize(for: 180)) == 180)
        precondition(LibraryWallGeometry.pinchZoomPercent(from: 100, magnification: 1.25) == 125)
        precondition(LibraryWallGeometry.pinchZoomPercent(from: 65, magnification: 0.8) == 60)
        precondition(LibraryWallGeometry.pinchZoomPercent(from: 200, magnification: 1.25) == 220)
        precondition(LibraryWallGeometry.pinchZoomPercent(from: 125, magnification: .nan) == 125)
        let link = "https://example.com/test"
        precondition(LibraryLinkOpening.browser.browserURL(kind: "link", source: link)?.absoluteString == link)
        precondition(LibraryLinkOpening.reader.browserURL(kind: "link", source: link) == nil)
        precondition(LibraryLinkOpening.browser.browserURL(kind: "image", source: link) == nil)
        precondition(LibraryLinkOpening.browser.browserURL(kind: "link", source: "file:///test") == nil)
        precondition(LibraryLinkOpening.browser.browserURL(kind: "link", source: "https://user@example.com") == nil)
        precondition(LibraryLayout.inboxLayout(nil) == .list)
        precondition(LibraryLayout.inboxLayout(.masonry) == .masonry)
        precondition(LibraryLayout.inboxLayout(.grid) == .list)
        for (kind, path, expected): (String, String?, String?) in [
            ("image", "/library/files/image.pNg", "PNG"),
            ("pdf", "/library/files/document.pdf", "PDF"),
            ("video", "/library/files/video.mp4", "MP4"),
            ("audio", "/library/files/voice.m4a", "M4A"),
            ("file", "/library/files/readme", nil),
            ("quote", nil, nil),
            ("link", nil, nil),
        ] {
            var fields: [String: Any] = [
                "id": "fixture", "title": "Fixture", "kind": kind, "body": "",
                "triage": "inbox", "spaces": [], "tags": [], "preference": "neutral",
                "favorite": false, "inbox": true, "trashed": false, "created_at": 0,
            ]
            fields["file"] = path
            fields["attachments"] = [["kind": "link_favicon", "path": "/library/files/icon.png"]]
            let item = try JSONDecoder().decode(Capture.self, from: JSONSerialization.data(withJSONObject: fields))
            precondition(item.displayFileType == expected)
        }
        for modifiers: NSEvent.ModifierFlags in [.command, .shift, [.shift, .command], .option, .control] {
            precondition(!LibraryCardOpening.singleClick.opens(on: 1, modifiers: modifiers))
            precondition(!LibraryCardOpening.doubleClick.opens(on: 2, modifiers: modifiers))
        }

        let model = LibraryModel()
        precondition(model.captureFilter["sort"] == "newest")
        precondition(model.availableSorts.map(\.label) == [
            "Newest first", "Oldest first", "Recently updated", "Title A–Z", "Title Z–A", "Random",
        ])
        for order in model.availableSorts + LibrarySort.history {
            model.sort = order
            precondition(model.captureFilter["sort"] == order.rawValue)
        }
        precondition(LibrarySort.titleDescending.rawValue == "title_desc")
        precondition(LibrarySort.oldestUpdated.rawValue == "updated_asc")
        precondition(LibrarySort.oldestOpened.rawValue == "opened_asc")
        precondition(LibraryModel().sort == .newest)

        model.sort = .titleDescending
        model.kind = "note"
        precondition(model.sort == .titleDescending)
        model.query = "fixture"
        precondition(model.availableSorts == [.relevance] + LibrarySort.primary)
        precondition(model.captureFilter["sort"] == "relevance")
        model.sort = .oldestOpened
        model.query = "fixture revised"
        precondition(model.sort == .oldestOpened)
        model.shuffleCaptures()
        model.undoShuffle()
        precondition(model.sort == .oldestOpened)
        model.query = ""
        precondition(model.sort == .titleDescending)

        model.shuffleCaptures()
        let seed = model.shuffleSeed
        model.query = "fixture"
        model.shuffleCaptures()
        model.query = " "
        precondition(model.sort == .shuffle && model.shuffleSeed == seed)
        model.shuffleCaptures()
        precondition(model.shuffleSeed != seed)
        model.undoShuffle()
        precondition(model.sort == .titleDescending)

        model.resetSortForNavigation()
        precondition(model.captureFilter["sort"] == "newest")
        model.query = "fixture"
        model.sort = .oldestOpened
        model.resetSortForNavigation()
        precondition(model.query == "fixture" && model.captureFilter["sort"] == "newest")
        model.query = ""
        precondition(model.sort == .newest)
        print("Display sort routing, navigation resets, search, and shuffle passed")
        for kind in ["note", "note", "image"] {
            _ = try await VaultRPC.call("save", ["title": "Search fixture", "kind": kind], vault: model.vault)
        }
        model.showsSearchKinds = true
        while model.loading { try await Task.sleep(for: .milliseconds(25)) }
        precondition(model.searchKinds == ["note", "image"])
        model.query = "fixture"
        model.kind = "image"
        while model.loading { try await Task.sleep(for: .milliseconds(25)) }
        precondition(model.searchKinds == ["note", "image"] && model.items.map(\.kind) == ["image"])
        model.query = ""
        model.kind = nil
        model.showsSearchKinds = false
        print("Search type choices and filtered result passed")

        let saved = try await VaultRPC.call("list", ["sort": "newest"], vault: model.vault)
        let items = try JSONDecoder().decode([Capture].self, from: saved)
        precondition(items.count == 3)
        let visible = [items[2], items[0]]
        let first = ReaderNeighbors(id: items[2].id, in: visible)
        let last = ReaderNeighbors(id: items[0].id, in: visible)
        let hidden = ReaderNeighbors(id: items[1].id, in: visible)
        precondition(first.previous == nil && first.next == items[0].id)
        precondition(last.previous == items[2].id && last.next == nil)
        precondition(hidden.previous == nil && hidden.next == nil)
        print("Reader navigation follows the supplied order and stops at its edges")

        if CommandLine.arguments.dropFirst().contains("--offscreen-controls") {
            try await exerciseControls(model)
        }
    }

    @MainActor private static func exerciseControls(_ model: LibraryModel) async throws {
        precondition(NSApplication.shared.setActivationPolicy(.prohibited))
        let suite = "org.thekozugroup.Scrollable.QA.DisplaySort.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let bounds = CGRect(x: -3000, y: -3000, width: 1280, height: 800)
        let panel = NSPanel(contentRect: bounds, styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: LibraryView(model: model)
            .environmentObject(model).defaultAppStorage(defaults))
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        precondition(!panel.isVisible && !panel.isKeyWindow)

        func labels(_ element: Any, depth: Int = 0) -> [String] {
            guard depth < 24, let ax = element as? any NSAccessibilityProtocol else { return [] }
            return [ax.accessibilityLabel()].compactMap { $0 }
                + (ax.accessibilityChildren() ?? []).flatMap { labels($0, depth: depth + 1) }
        }
        let before = labels(host)
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, characters: "l", charactersIgnoringModifiers: "l",
            isARepeat: false, keyCode: 37)!
        let handled = host.performKeyEquivalent(with: key)
        try await Task.sleep(for: .milliseconds(150))
        let after = labels(host)
        print("Hidden panel accessibility labels before Cmd-L: \(before)")
        print("Cmd-L performKeyEquivalent returned \(handled); labels after: \(after)")
        precondition(handled, "The offscreen LibraryView did not handle Cmd-L")
        precondition(!panel.isVisible && !panel.isKeyWindow)
    }
}
