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
        precondition(draft.canSave)

        var chosen: [GlobalCaptureAction] = []
        let panel = GlobalCapturePanel(content: GlobalCaptureController.picker { chosen.append($0) })
        precondition(panel.canBecomeKey && panel.isFloatingPanel && panel.styleMask.contains(.nonactivatingPanel))
        let view = panel.contentView!
        panel.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        precondition(view.bounds.size == NSSize(width: 300, height: 330) && !panel.isVisible)
        let rows = view.subviews.compactMap { $0 as? NSStackView }.first!
        let buttons = rows.arrangedSubviews.compactMap { $0 as? NSButton }
        precondition(buttons.map(\.title) == actions.map(\.title))
        precondition(buttons.map(\.keyEquivalent) == actions.map { String($0.key) })
        for button in buttons { button.performClick(nil) }
        precondition(chosen == actions)
        view.moveDown(nil)
        view.insertNewline(nil)
        precondition(chosen.last == .quote)
        panel.cancelOperation(nil)
        precondition(!panel.isVisible)
        print("Global capture panel layout, button and keyboard routing, and draft validation passed")
    }
}
