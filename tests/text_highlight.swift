import AppKit
import SwiftUI

@main
struct TextHighlightFixture {
    @MainActor static func main() async throws {
        precondition(CommandLine.arguments.count == 2)
        precondition(NSApplication.shared.setActivationPolicy(.prohibited))
        let vault = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let model = LibraryModel()
        precondition(model.vault.standardizedFileURL == vault.standardizedFileURL)

        let passage = "👩🏽‍💻 café e\u{301}"
        let original = "# Synthetic note\n\nBefore **\(passage)** and [a link](https://example.invalid)."
        let edited = "Inserted paragraph 🧪\n\n" + original
        try await model.persistDraft(["title": "Text highlight fixture", "kind": "note", "body": original], id: nil)
        let data = try await VaultRPC.call("list", [:], vault: vault)
        let captures = try JSONDecoder().decode([Capture].self, from: data)
        precondition(captures.count == 1)
        let capture = captures[0]

        let window = NSPanel(contentRect: NSRect(x: -3000, y: -3000, width: 720, height: 520),
            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }

        func mount(_ item: Capture) async throws -> (NSHostingView<some View>, NSTextView) {
            let host = NSHostingView(rootView: CaptureReader(item: item, recordsOpen: false).environmentObject(model))
            window.contentView = host
            for _ in 0..<200 {
                host.layoutSubtreeIfNeeded()
                if let text = noteView(in: host), !text.string.isEmpty { return (host, text) }
                try await Task.sleep(for: .milliseconds(20))
            }
            throw LibraryFailure("Saved note surface did not mount")
        }

        let (_, view) = try await mount(capture)
        let rendered = view.string as NSString
        let selection = rendered.range(of: passage, options: .literal)
        precondition(selection.location != NSNotFound && rendered.substring(with: selection) == passage)
        precondition(!view.string.contains("**") && !view.string.contains("example.invalid"))
        view.setSelectedRange(selection)
        let event = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)!

        // Dispatch the selection menu's production AppKit action without opening the menu.
        var dispatched = false
        for _ in 0..<200 {
            let menu = view.delegate?.textView?(view, menu: NSMenu(), for: event, at: selection.location)
            if let item = menu?.item(withTitle: "Highlight"), let action = item.action {
                dispatched = NSApp.sendAction(action, to: item.target, from: item)
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        precondition(dispatched)
        for _ in 0..<200 {
            if view.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: selection.location,
                                                      effectiveRange: nil) != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        assertPainted(view, range: selection)

        let anchors = try await annotations(id: capture.id, vault: vault)
        precondition(anchors.count == 1)
        let anchor = anchors[0]
        precondition(anchor.kind == "highlight" && anchor.page == nil && anchor.start == selection.location
            && anchor.length == selection.length && anchor.quote == passage)
        precondition(ReaderAnchor(page: nil, range: NSRange(location: selection.location + 1, length: 1),
                                  source: view.string) == nil)

        window.contentView = nil
        try await model.persistDraft(["body": edited], id: capture.id)
        let reopenedData = try await VaultRPC.call("read", ["id": capture.id], vault: vault)
        let reopened = try JSONDecoder().decode(Capture.self, from: reopenedData)
        precondition(reopened.id == capture.id && reopened.body == edited)
        let (_, updatedView) = try await mount(reopened)
        let relocated = (updatedView.string as NSString).range(of: passage, options: .literal)
        precondition(relocated.location > selection.location && anchor.anchor?.resolved(in: updatedView.string) == relocated)
        precondition(anchor.anchor?.resolved(in: "x \(passage) and \(passage)") == nil)
        precondition(anchor.anchor?.resolved(in: "Removed completely") == nil)
        for _ in 0..<200 {
            if updatedView.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: relocated.location,
                                                             effectiveRange: nil) != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        assertPainted(updatedView, range: relocated)
        let after = try await annotations(id: capture.id, vault: vault)
        precondition(after == anchors)
        precondition(!window.isVisible && !window.isKeyWindow)
        print("Native menu highlight persisted rendered UTF-16 range \(selection), repainted at \(relocated) after editing and reopening.")
    }

    private static func annotations(id: String, vault: URL) async throws -> [ReaderAnnotation] {
        let data = try await VaultRPC.call("annotations", ["id": id], vault: vault)
        return try JSONDecoder().decode([ReaderAnnotation].self, from: data)
    }

    @MainActor private static func noteView(in view: NSView) -> NSTextView? {
        if let text = view as? NSTextView, text.accessibilityLabel() == "Saved note" { return text }
        return view.subviews.lazy.compactMap { noteView(in: $0) }.first
    }

    @MainActor private static func assertPainted(_ view: NSTextView, range: NSRange) {
        var effective = NSRange()
        let color = view.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location,
                                                            effectiveRange: &effective) as? NSColor
        precondition(color != nil && effective == range)
    }
}
