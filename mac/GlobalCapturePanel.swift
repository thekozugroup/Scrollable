import AppKit
import SwiftUI

enum GlobalCaptureAction: String, CaseIterable {
    case note, quote, link, media, voice, screenshot, search, openApp

    var title: String { self == .openApp ? "Open App" : rawValue.capitalized }

    var key: Character {
        switch self {
        case .voice: "v"
        case .screenshot: "s"
        case .search: "f"
        case .openApp: "o"
        default: rawValue.first!
        }
    }

    var symbol: String {
        switch self {
        case .note: "note.text"
        case .quote: "quote.opening"
        case .link: "link"
        case .media: "photo.on.rectangle"
        case .voice: "mic"
        case .screenshot: "screenshot"
        case .search: "magnifyingglass"
        case .openApp: "macwindow"
        }
    }

    enum Destination: Equatable {
        case draft(String), media, voice, screenshot, search, library
    }

    var destination: Destination {
        switch self {
        case .note, .quote, .link: .draft(rawValue)
        case .media: .media
        case .voice: .voice
        case .screenshot: .screenshot
        case .search: .search
        case .openApp: .library
        }
    }
}

@MainActor
final class GlobalCapturePanel: NSPanel {
    var onBack: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onEscape: (() -> Bool)?
    var onUpArrow: (() -> Bool)?
    var onCommandReturn: (() -> Void)?
    var onPickerKey: ((Character) -> Bool)?
    init(content: NSView, isDraft: Bool = false) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: isDraft ? 510 : 380, height: isDraft ? 480 : 213),
                   styleMask: isDraft ? [.titled, .closable, .utilityWindow, .nonactivatingPanel]
                                      : [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        title = "Quick Capture"
        if !isDraft {
            isOpaque = false
            backgroundColor = .clear
            hasShadow = true
        }
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = content
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        if onEscape?() == true { return }
        if let onBack { onBack() } else { orderOut(sender); onDismiss?() }
    }

    override func close() { super.close(); onDismiss?() }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.keyCode == 53 && flags.isEmpty && onEscape?() == true { return }
            if event.keyCode == 126 && flags.subtracting([.numericPad, .function]).isEmpty && onUpArrow?() == true { return }
            if event.keyCode == 36, flags == .command, let onCommandReturn {
                onCommandReturn()
                return
            }
            if onBack != nil && ((event.keyCode == 53 && flags.isEmpty) || (event.charactersIgnoringModifiers == "[" && flags == .command)) {
                onBack?()
                return
            }
            if flags.isEmpty, let key = event.charactersIgnoringModifiers?.lowercased().first, onPickerKey?(key) == true { return }
        }
        super.sendEvent(event)
    }
}

@MainActor
final class GlobalCaptureController {
    private let model: LibraryModel
    private let openLibrary: () -> Void
    private let openQuickSearch: () -> Void
    private var panel: GlobalCapturePanel?
    private var draftWindows: [String: GlobalCapturePanel] = [:]
    private var draftVault: URL?
    private var draftGenerations: [String: UUID] = [:]

    static func pickerAction(for key: Character) -> GlobalCaptureAction? {
        GlobalCaptureAction.allCases.first { $0.key == key }
    }

    init(model: LibraryModel, openLibrary: @escaping () -> Void, openQuickSearch: @escaping () -> Void) {
        self.model = model
        self.openLibrary = openLibrary
        self.openQuickSearch = openQuickSearch
    }

    func show() {
        discardDrafts()
        showPicker()
    }

    private func showPicker() {
        if panel == nil {
            panel = GlobalCapturePanel(content: Self.picker { [weak self] action in self?.choose(action) })
            panel?.onDismiss = { [weak self] in self?.discardDrafts() }
            panel?.onPickerKey = { [weak self] key in
                guard let self else { return false }
                if key == "c" { self.panel?.orderOut(nil); self.discardDrafts(); QuickCaptureMenu.color(model: self.model); return true }
                guard let action = Self.pickerAction(for: key) else { return false }
                self.choose(action)
                return true
            }
        }
        guard let panel else { return }
        if !panel.isVisible {
            (panel.contentView as? GlobalCapturePicker)?.resetSelection()
            panel.center()
        }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel.contentView)
    }

    static func picker(choose: @escaping (GlobalCaptureAction) -> Void) -> NSView {
        GlobalCapturePicker(choose: choose)
    }

    func choose(_ action: GlobalCaptureAction) {
        panel?.orderOut(nil)
        switch action.destination {
        case let .draft(kind):
            if draftVault != nil && draftVault != model.vault { discardDrafts() }
            if let existing = draftWindows[kind] { existing.makeKeyAndOrderFront(nil); return }
            let target = model.vault
            let library = model.spaceDragLibrary
            draftVault = target
            let generation = UUID()
            draftGenerations[kind] = generation
            var draft = CaptureDraft()
            draft.kind = kind
            draft.spaces = model.space.map { [$0] } ?? []
            let window = GlobalCapturePanel(content: NSView(), isDraft: true)
            window.onBack = { [weak self, weak window] in window?.orderOut(nil); self?.showPicker() }
            window.onDismiss = { [weak self] in
                guard self?.draftGenerations[kind] == generation else { return }
                self?.draftWindows.removeValue(forKey: kind)
                self?.draftGenerations.removeValue(forKey: kind)
            }
            window.title = "New \(action.title)"
            window.contentView = NSHostingView(rootView: CaptureEditor(
                draft: draft, spaces: model.spaceRows, close: { [weak window] in window?.close() },
                save: { [model] fields in
                    guard model.vault == target, model.spaceDragLibrary == library else {
                        throw LibraryFailure("The active library changed. Return to the original library before saving this draft.")
                    }
                    return try await model.saveNewCapture(fields, keepReceipt: true)
                }
            ))
            draftWindows[kind] = window
            window.center()
            window.makeKeyAndOrderFront(nil)
        case .media:
            NSApp.activate(ignoringOtherApps: true)
            model.reviewMediaCapture()
        case .voice: QuickCaptureMenu.recordVoice(model: model)
        case .screenshot: QuickCaptureMenu.screenshot(model: model)
        case .search: openQuickSearch()
        case .library: openLibrary()
        }
    }

    private func discardDrafts() {
        let windows = Array(draftWindows.values)
        draftWindows.removeAll()
        draftGenerations.removeAll()
        draftVault = nil
        for window in windows { window.onDismiss = nil; window.close() }
    }
}

private final class GlobalCapturePicker: NSView {
    private let choose: (GlobalCaptureAction) -> Void
    private var buttons: [GlobalCaptureButton] = []
    private var index = 0

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(choose: @escaping (GlobalCaptureAction) -> Void) {
        self.choose = choose
        super.init(frame: NSRect(x: 0, y: 0, width: 380, height: 213))
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true

        let heading = NSTextField(labelWithString: "Quick Capture")
        heading.font = .systemFont(ofSize: 13, weight: .semibold)
        heading.frame = NSRect(x: 12, y: 12, width: 260, height: 18)
        addSubview(heading)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")!,
                             target: self, action: #selector(closePicker))
        close.setAccessibilityLabel("Close")
        close.isBordered = false
        close.frame = NSRect(x: 343.5, y: 5.5, width: 29, height: 29)
        close.keyEquivalent = "\u{1b}"
        close.keyEquivalentModifierMask = []
        addSubview(close)

        let width = bounds.width / 3
        for (index, action) in GlobalCaptureAction.allCases.enumerated() {
            let button = GlobalCaptureButton(title: action.title, target: self, action: #selector(selectAction(_:)))
            button.image = NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)
            button.tag = index
            button.keyEquivalent = String(action.key)
            button.keyEquivalentModifierMask = []
            button.toolTip = "Press \(String(action.key).uppercased())"
            button.setAccessibilityLabel(action.title)
            button.isFooter = index >= 6
            if button.isFooter {
                let center: CGFloat = index == 6 ? 98 : 288
                button.frame = NSRect(x: center - 92, y: 177, width: 184, height: 36)
            } else {
                button.frame = NSRect(x: CGFloat(index % 3) * width,
                                      y: 40 + CGFloat(index / 3) * 68, width: width, height: 68)
            }
            buttons.append(button)
            addSubview(button)
        }
        resetSelection()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        for y: CGFloat in [39.5, 107.5, 176.5] {
            NSRect(x: 0, y: y, width: bounds.width, height: 0.5).fill()
        }
        for column in 1...2 {
            NSRect(x: CGFloat(column) * bounds.width / 3, y: 40, width: 0.5, height: 136).fill()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = self
    }

    func resetSelection() { select(0) }

    @objc private func selectAction(_ sender: NSButton) {
        choose(GlobalCaptureAction.allCases[sender.tag])
    }

    @objc private func closePicker() { window?.cancelOperation(nil) }

    override func cancelOperation(_ sender: Any?) { closePicker() }
    override func moveUp(_ sender: Any?) { select(index >= 6 ? index - 4 : max(0, index - 3)) }
    override func moveDown(_ sender: Any?) { select(index < 3 ? index + 3 : index < 6 ? (index == 3 ? 6 : 7) : index) }
    override func moveLeft(_ sender: Any?) { select(max(0, index - 1)) }
    override func moveRight(_ sender: Any?) { select(min(buttons.count - 1, index + 1)) }
    override func insertNewline(_ sender: Any?) { choose(GlobalCaptureAction.allCases[index]) }

    override func keyDown(with event: NSEvent) {
        interpretKeyEvents([event])
    }

    private func select(_ next: Int) {
        buttons[index].isCurrent = false
        index = next
        buttons[index].isCurrent = true
    }
}

private final class GlobalCaptureButton: NSButton {
    var isFooter = false
    var isCurrent = false {
        didSet {
            setAccessibilitySelected(isCurrent)
            needsDisplay = true
        }
    }

    override var isFlipped: Bool { true }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled, window?.isVisible == true, action != nil else { return false }
        // The action dismisses this window. Acknowledge the AX press before replacing its target.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isEnabled, self.window?.isVisible == true else { return }
            self.sendAction(self.action, to: self.target)
        }
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isCurrent || isHighlighted {
            NSColor.controlAccentColor.withAlphaComponent(0.19).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 3), xRadius: 6, yRadius: 6).fill()
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.labelColor
        ]
        let label = NSAttributedString(string: title, attributes: attributes)
        let size = label.size()
        let x = isFooter ? (bounds.width - size.width - 18) / 2 : 12
        let y = isFooter ? (bounds.height - size.height) / 2 : 15
        let imageRect = NSRect(x: x, y: isFooter ? 11 : 40, width: 14, height: 14)
        image?.draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: 1,
                    respectFlipped: true, hints: nil)
        label.draw(at: NSPoint(x: isFooter ? x + 18 : x, y: y))
    }
}
