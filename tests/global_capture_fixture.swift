import AppKit
import Carbon

@main
enum GlobalCaptureFixture {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let suite = "org.thekozugroup.Scrollable.QA.Shortcuts.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let shortcuts = ShortcutBindings(defaults: defaults)
        precondition(shortcuts.binding(for: .library)?.label == "⌘1")
        precondition(shortcuts.binding(for: .quickCapture)?.label == "⇧⌘C")
        precondition(shortcuts.binding(for: .quickNote) == nil)
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .option, .command],
                                     timestamp: 0, windowNumber: 0, context: nil, characters: "9",
                                     charactersIgnoringModifiers: "9", isARepeat: false, keyCode: UInt16(kVK_ANSI_9))!
        let custom = ShortcutBinding(event: event)
        precondition(custom?.label == "⌃⌥⌘9")
        precondition(shortcuts.set(custom, for: .library) == nil)
        precondition(shortcuts.set(custom, for: .graph) != nil)
        precondition(shortcuts.set(ShortcutBinding(kVK_ANSI_Q, "q"), for: .library) != nil)
        precondition(ShortcutBindings(defaults: defaults).binding(for: .library) == custom)
        precondition(shortcuts.set(nil, for: .library) == nil)
        precondition(ShortcutBindings(defaults: defaults).keyboardShortcut(for: .library) == nil)
        precondition(shortcuts.set(custom, for: .quickNote) == nil)
        precondition(shortcuts.resetApp() == nil)
        let restored = ShortcutBindings(defaults: defaults)
        precondition(restored.binding(for: .library)?.label == "⌘1")
        precondition(restored.binding(for: .quickNote) == custom)
        precondition(shortcuts.set(nil, for: .graph) == nil)
        precondition(shortcuts.set(ShortcutAction.graph.defaultBinding, for: .quickLink) == nil)
        precondition(shortcuts.resetApp() != nil)
        precondition(shortcuts.binding(for: .graph) == nil)

        let destinations = ShortcutAction.destinations.map(\.title)
        precondition(Set(destinations).count == destinations.count && destinations.contains("Similarity Graph"))
        precondition(restored.binding(for: .graph)?.label == "⌘2")
        let legacy = ["inbox": custom, "quickLink": ShortcutAction.graph.defaultBinding]
        defaults.set(try JSONEncoder().encode(legacy), forKey: "customKeyboardShortcuts")
        let migrated = ShortcutBindings(defaults: defaults)
        precondition(migrated.binding(for: .library) == custom && migrated.binding(for: .graph) == nil)
        precondition(migrated.binding(for: .quickLink)?.label == "⌘2")

        let actions = GlobalCaptureAction.allCases
        precondition(actions.map(\.title) == ["Note", "Quote", "Link", "Media", "Screenshot", "Search", "Open App"])
        precondition(Set(actions.map(\.key)).count == actions.count)
        precondition(actions.map(\.destination) == [
            .draft("note"), .draft("quote"), .draft("link"), .media, .screenshot,
            .search, .library
        ])
        var draft = CaptureDraft()
        draft.body = " \n  "
        precondition(!draft.canSave && !draft.hasNoteContent)
        draft.url = "file:///private/secret"
        precondition(!draft.canSave && draft.hasNoteContent && draft.invalidSource)
        draft.url = "https://example.org/project"
        precondition(draft.canSave && !draft.invalidSource && draft.fields["title"] as? String == draft.url)
        draft.body = "# Example project"
        draft.tags = "editorial, print"
        precondition(draft.hasNoteContent && draft.fields["title"] == nil)
        precondition(draft.fields["kind"] as? String == "note" && draft.fields["url"] as? String == draft.url)
        precondition(draft.fields["tags"] as? [String] == ["editorial", "print"])
        draft.url = ""
        draft.tags = ""
        draft.body = "Synthetic text"
        precondition(draft.canSave && draft.fields["title"] == nil)
        draft.body = "### Synthetic subheading"
        precondition(draft.fields["title"] == nil)
        draft.body = "# Synthetic **title** 🌊\n\nThe original paragraph."
        precondition(draft.fields["title"] == nil)
        precondition(draft.fields["body"] as? String == draft.body)
        draft.title = "My own title"
        precondition(draft.fields["title"] as? String == draft.title)

        var chosen: [GlobalCaptureAction] = []
        let panel = GlobalCapturePanel(content: GlobalCaptureController.picker { chosen.append($0) })
        precondition(panel.canBecomeKey && panel.isFloatingPanel && panel.styleMask.contains(.nonactivatingPanel))
        let view = panel.contentView!
        panel.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        precondition(panel.frame.size == NSSize(width: 380, height: 213) && !panel.isVisible)
        precondition(view.bounds.size == panel.frame.size && view.isFlipped)
        let controls = view.subviews.compactMap { $0 as? NSButton }
        let buttons = Array(controls.dropFirst())
        precondition(buttons.map(\.title) == actions.map(\.title))
        precondition(buttons.map(\.keyEquivalent) == actions.map { String($0.key) })
        precondition(controls.first?.keyEquivalent == "\u{1b}")
        precondition(controls.first?.frame == NSRect(x: 343.5, y: 5.5, width: 29, height: 29))
        let tileWidth = 380.0 / 3
        for (index, tile) in buttons.prefix(3).enumerated() {
            precondition(tile.frame == NSRect(x: CGFloat(index) * tileWidth, y: 40, width: tileWidth, height: 68))
        }
        precondition(buttons[3].frame == NSRect(x: 0, y: 108, width: 190, height: 68))
        precondition(buttons[4].frame == NSRect(x: 190, y: 108, width: 190, height: 68))
        precondition(buttons.suffix(2).map { $0.frame.midX } == [98, 288])
        precondition(buttons.suffix(2).allSatisfy { $0.frame.minY == 177 && $0.frame.midY == 195 })
        precondition(panel.initialFirstResponder === view)
        precondition(buttons[0].isAccessibilitySelected())
        view.insertNewline(nil)
        precondition(chosen == [.note])
        chosen = []
        precondition(!buttons[0].accessibilityPerformPress(), "A hidden picker cannot accept an AX press")
        for button in buttons { button.performClick(nil) }
        precondition(chosen == actions)
        view.moveRight(nil)
        view.insertNewline(nil)
        precondition(chosen.last == .quote)
        view.moveDown(nil)
        view.insertNewline(nil)
        precondition(chosen.last == .media)
        precondition(buttons[3].isAccessibilitySelected() && !buttons[0].isAccessibilitySelected())
        view.moveDown(nil)
        view.insertNewline(nil)
        precondition(chosen.last == .search)
        view.moveUp(nil)
        view.moveRight(nil)
        view.moveUp(nil)
        view.insertNewline(nil)
        precondition(chosen.last == .link)
        for (key, action) in [("n", GlobalCaptureAction.note), ("f", .search), ("o", .openApp)] {
            precondition(view.performKeyEquivalent(with: keyEvent(key)))
            precondition(chosen.last == action)
        }
        precondition(view.performKeyEquivalent(with: keyEvent("\u{1b}")))
        var routed: [Character] = []
        panel.onPickerKey = { key in
            guard GlobalCaptureController.pickerAction(for: key) != nil else { return false }
            routed.append(key)
            return true
        }
        for key in ["n", "q", "l", "m", "v", "s", "f", "o", "c"] {
            panel.sendEvent(keyEvent(key))
        }
        precondition(routed == Array("nqlmsfo"))
        precondition(GlobalCaptureController.pickerAction(for: "n") == .note)
        var backCount = 0
        var closeCount = 0
        let draftPanel = GlobalCapturePanel(content: NSView(), isDraft: true)
        draftPanel.onBack = { backCount += 1 }
        draftPanel.onDismiss = { closeCount += 1 }
        draftPanel.sendEvent(keyEvent("\u{1b}", keyCode: 53))
        draftPanel.sendEvent(keyEvent("[", modifiers: .command))
        precondition(backCount == 2 && closeCount == 0)
        draftPanel.close()
        precondition(closeCount == 1)
        panel.cancelOperation(nil)
        precondition(!panel.isVisible)
        print("Global capture panel layout, button and keyboard routing, and draft validation passed")
    }

    private static func keyEvent(_ key: String, modifiers: NSEvent.ModifierFlags = [], keyCode: UInt16 = 0) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                         windowNumber: 0, context: nil, characters: key,
                         charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode)!
    }
}
