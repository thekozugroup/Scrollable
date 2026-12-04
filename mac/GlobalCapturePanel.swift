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
        case draft(String), media, voice, screenshot, library(String?)
    }

    var destination: Destination {
        switch self {
        case .note, .quote, .link: .draft(rawValue)
        case .media: .media
        case .voice: .voice
        case .screenshot: .screenshot
        case .search: .library("ScrollableSearch")
        case .openApp: .library(nil)
        }
    }
}

@MainActor
final class GlobalCapturePanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 300, height: 330),
                   styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        title = "Quick Capture"
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = content
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { orderOut(sender) }
}

@MainActor
final class GlobalCaptureController {
    private let model: LibraryModel
    private let openLibrary: (String?) -> Void
    private var panel: GlobalCapturePanel?

    init(model: LibraryModel, openLibrary: @escaping (String?) -> Void) {
        self.model = model
        self.openLibrary = openLibrary
    }

    func show() {
        if panel == nil {
            panel = GlobalCapturePanel(content: Self.picker { [weak self] action in self?.choose(action) })
        }
        guard let panel else { return }
        if !panel.isVisible { panel.center() }
        panel.makeKeyAndOrderFront(nil)
    }

    static func picker(choose: @escaping (GlobalCaptureAction) -> Void) -> NSView {
        GlobalCapturePicker(choose: choose)
    }

    private func choose(_ action: GlobalCaptureAction) {
        panel?.orderOut(nil)
        switch action.destination {
        case let .draft(kind):
            let target = model.vault
            var draft = CaptureDraft()
            draft.kind = kind
            draft.spaces = model.space.map { [$0] } ?? []
            let window = GlobalCapturePanel(content: NSView())
            window.title = "New \(action.title)"
            window.setContentSize(NSSize(width: 510, height: 480))
            window.contentView = NSHostingView(rootView: CaptureEditor(
                draft: draft, spaces: model.spaces, close: { [weak window] in window?.close() },
                save: { [model] fields in
                    guard model.vault == target else {
                        throw LibraryFailure("The active library changed. Return to the original library before saving this draft.")
                    }
                    try await model.persistDraft(fields, id: nil)
                }
            ))
            draftWindows = draftWindows.filter(\.isVisible)
            draftWindows.append(window)
            window.center()
            window.makeKeyAndOrderFront(nil)
        case .media:
            NSApp.activate(ignoringOtherApps: true)
            model.reviewMediaCapture()
        case .voice: QuickCaptureMenu.recordVoice(model: model)
        case .screenshot: QuickCaptureMenu.screenshot(model: model)
        case let .library(notification): openLibrary(notification)
        }
    }

    private var draftWindows: [GlobalCapturePanel] = []
}

private final class GlobalCapturePicker: NSView {
    private let choose: (GlobalCaptureAction) -> Void
    private let rows = NSStackView()
    private var index = 0

    override var acceptsFirstResponder: Bool { true }

    init(choose: @escaping (GlobalCaptureAction) -> Void) {
        self.choose = choose
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 330))
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 4
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)
        ])
        for (index, action) in GlobalCaptureAction.allCases.enumerated() {
            if action == .search {
                let separator = NSBox()
                separator.boxType = .separator
                rows.addArrangedSubview(separator)
                separator.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
            }
            let button = NSButton(title: action.title, target: self, action: #selector(selectAction(_:)))
            button.image = NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.alignment = .left
            button.bezelStyle = .rounded
            button.tag = index
            button.keyEquivalent = String(action.key)
            button.keyEquivalentModifierMask = []
            button.toolTip = "Press \(String(action.key).uppercased())"
            rows.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
            button.heightAnchor.constraint(equalToConstant: 33).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = self
    }

    @objc private func selectAction(_ sender: NSButton) {
        choose(GlobalCaptureAction.allCases[sender.tag])
    }

    override func moveUp(_ sender: Any?) { moveSelection(by: -1) }
    override func moveDown(_ sender: Any?) { moveSelection(by: 1) }
    override func insertNewline(_ sender: Any?) { choose(GlobalCaptureAction.allCases[index]) }

    override func keyDown(with event: NSEvent) {
        interpretKeyEvents([event])
    }

    private func moveSelection(by delta: Int) {
        let buttons = rows.arrangedSubviews.compactMap { $0 as? NSButton }
        buttons[index].highlight(false)
        index = (index + delta + buttons.count) % buttons.count
        buttons[index].highlight(true)
    }
}
