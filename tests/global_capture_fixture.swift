import AppKit

@main
enum GlobalCaptureFixture {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        precondition(CaptureShortcuts.action(for: 1) == "ScrollableGlobalCapture")
        precondition(CaptureShortcuts.action(for: 2) == "ScrollableSearch")
        precondition(CaptureShortcuts.action(for: 3) == "ScrollableScreenshot")
        precondition(CaptureShortcuts.action(for: 0) == nil)

        let actions = GlobalCaptureAction.allCases
        precondition(actions.map(\.title) == ["Note", "Quote", "Link", "Media", "Voice", "Screenshot", "Search", "Open App"])
        precondition(Set(actions.map(\.key)).count == actions.count)
        precondition(actions.map(\.destination) == [
            .draft("note"), .draft("quote"), .draft("link"), .media, .voice, .screenshot,
            .library("ScrollableSearch"), .library(nil)
        ])
        var draft = CaptureDraft()
        draft.body = " \n  "
        precondition(!draft.canSave)
        draft.body = "Synthetic text"
        precondition(draft.canSave && draft.fields["title"] as? String == "Untitled")
        draft.body = "### Synthetic subheading"
        precondition(draft.fields["title"] as? String == "Untitled")
        draft.body = "# Synthetic **title** 🌊\n\nThe original paragraph."
        precondition(draft.fields["title"] as? String == "Synthetic title 🌊")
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
        for (index, tile) in buttons.prefix(6).enumerated() {
            precondition(tile.frame == NSRect(x: CGFloat(index % 3) * tileWidth,
                                             y: 40 + CGFloat(index / 3) * 68,
                                             width: tileWidth, height: 68))
        }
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
        precondition(chosen.last == .voice)
        precondition(buttons[4].isAccessibilitySelected() && !buttons[0].isAccessibilitySelected())
        for (key, action) in [("n", GlobalCaptureAction.note), ("f", .search), ("o", .openApp)] {
            precondition(view.performKeyEquivalent(with: keyEvent(key)))
            precondition(chosen.last == action)
        }
        precondition(view.performKeyEquivalent(with: keyEvent("\u{1b}")))
        var routed: [Character] = []
        panel.onPickerKey = { key in routed.append(key); return GlobalCaptureController.pickerAction(for: key) != nil || key == "c" }
        for key in ["n", "q", "l", "m", "v", "s", "f", "o", "c"] {
            panel.sendEvent(keyEvent(key))
        }
        precondition(routed == Array("nqlmvsfoc"))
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
