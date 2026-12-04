import AppKit

@objc(ScrollableShareViewController)
final class ShareViewController: NSViewController {
    private let status = NSTextField(wrappingLabelWithString: "Reading shared content…")
    private let openButton = NSButton(title: "Open Capture Draft", target: nil, action: nil)
    private var draftURL: URL?
    private var attachment: SharedAttachment?
    private var opening = false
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
            do {
                let staged = try await ShareDraft.loadAttachment(items)
                let draft = if let staged { staged.launchURL } else { await ShareDraft.load(items) }
                guard let self, !Task.isCancelled else {
                    try? staged?.discard()
                    return
                }
                attachment = staged
                draftURL = draft
                status.stringValue = draft == nil
                    ? "Share a file, image, web link, or plain text to create a draft."
                    : "Review and save this capture in Scrollable."
                openButton.isEnabled = draft != nil
                if staged?.directPDF == true {
                    status.stringValue = "Saving PDF to Scrollable…"
                    openButton.title = "Retry"
                    openDraft()
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.status.stringValue = "Couldn’t prepare the shared attachment. Share one regular file up to 256 MiB."
            }
        }
    }

    @objc private func openDraft() {
        guard let draftURL, !opening else { return }
        guard let app = Self.containingApp(executableURL: Bundle.main.executableURL)
            ?? Self.containingApp(executableURL: Bundle(for: ShareViewController.self).executableURL) else {
            status.stringValue = "Could not locate the containing Scrollable app."
            return
        }

        do {
            attachment = try attachment?.publish()
        } catch {
            status.stringValue = "Could not stage the attachment for Scrollable."
            return
        }
        opening = true
        openButton.isEnabled = false
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = attachment?.directPDF != true
        NSWorkspace.shared.open([draftURL], withApplicationAt: app, configuration: configuration) { [weak self] _, error in
            Task { @MainActor in
                guard let self else { return }
                if error != nil {
                    self.opening = false
                    self.status.stringValue = self.attachment?.directPDF == true
                        ? "Could not open Scrollable. Retry here or open the app to finish saving the PDF."
                        : "Could not open Scrollable. Try opening the app first."
                    self.openButton.isEnabled = true
                } else {
                    self.extensionContext?.completeRequest(returningItems: nil)
                }
            }
        }
    }

    nonisolated static func containingApp(executableURL: URL?) -> URL? {
        guard let executableURL, executableURL.isFileURL else { return nil }
        let executable = executableURL.standardizedFileURL
        let suffix = ["Contents", "PlugIns", "ScrollableShare.appex", "Contents", "MacOS", "ScrollableShare"]
        let components = executable.pathComponents
        guard components.count > suffix.count, Array(components.suffix(suffix.count)) == suffix,
              (components[components.count - suffix.count - 1] as NSString).pathExtension == "app" else {
            return nil
        }
        // Use the embedded executable's outer bundle even when sandboxing prevents reading its Info.plist.
        return URL(fileURLWithPath: NSString.path(withComponents: Array(components.dropLast(suffix.count))),
                   isDirectory: true)
    }

    @objc private func cancelShare() {
        guard !opening else { return }
        loadTask?.cancel()
        if let attachment, !attachment.directPDF || attachment.directory.lastPathComponent.hasPrefix(".") {
            try? attachment.discard()
        }
        attachment = nil
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}
