import AppKit

@objc(ScrollableShareViewController)
final class ShareViewController: NSViewController {
    private let status = NSTextField(wrappingLabelWithString: "Reading shared content…")
    private let openButton = NSButton(title: "Open Capture Draft", target: nil, action: nil)
    private var draftURL: URL?
    private var loadTask: Task<Void, Never>?

    override func loadView() {
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelShare))
        cancel.keyEquivalent = "\u{1b}"
        openButton.target = self
        openButton.action = #selector(openDraft)
        openButton.keyEquivalent = "\r"
        openButton.isEnabled = false
        let row = NSStackView(views: [cancel, openButton])
        row.spacing = 8
        let stack = NSStackView(views: [status, row])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 350, height: 125))
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        preferredContentSize = container.frame.size
        view = container
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard loadTask == nil else { return }
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        loadTask = Task { [weak self] in
            let draft = await ShareDraft.load(items)
            guard let self, !Task.isCancelled else { return }
            draftURL = draft
            status.stringValue = draft == nil
                ? "Share a web link or plain text to create a Scrollable draft."
                : "Review and save this capture in Scrollable."
            openButton.isEnabled = draft != nil
        }
    }

    @objc private func openDraft() {
        guard let draftURL else { return }
        let extensionURL = Bundle(for: ShareViewController.self).bundleURL
        let app = extensionURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard extensionURL.pathExtension == "appex", app.pathExtension == "app",
              Bundle(url: app)?.bundleIdentifier == "org.thekozugroup.Scrollable" else {
            status.stringValue = "Could not locate the containing Scrollable app."
            return
        }

        openButton.isEnabled = false
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([draftURL], withApplicationAt: app, configuration: configuration) { [weak self] _, error in
            Task { @MainActor in
                guard let self else { return }
                if error != nil {
                    self.status.stringValue = "Could not open Scrollable. Try opening the app first."
                    self.openButton.isEnabled = true
                } else {
                    self.extensionContext?.completeRequest(returningItems: nil)
                }
            }
        }
    }

    @objc private func cancelShare() {
        loadTask?.cancel()
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}
