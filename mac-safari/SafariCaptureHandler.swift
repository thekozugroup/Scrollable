import AppKit
import SafariServices

@objc(ScrollableSafariCaptureHandler)
final class SafariCaptureHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        guard let message, let draft = Self.draftURL(message),
              let app = Self.containingApp(Bundle(for: Self.self).bundleURL) else {
            Self.reply(context, error: "Could not prepare a Scrollable draft.")
            return
        }

        DispatchQueue.main.async {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.open([draft], withApplicationAt: app, configuration: configuration) { _, error in
                Self.reply(context, error: error == nil ? nil : "Could not open Scrollable. Open the app and try again.")
            }
        }
    }

    static func draftURL(_ message: [String: Any]) -> URL? {
        guard message["action"] as? String == "openDraft",
              let raw = message["url"] as? String, raw.utf8.count <= 4096,
              let page = URLComponents(string: raw),
              let scheme = page.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = page.host, !host.isEmpty, page.user == nil, page.password == nil,
              let source = page.url else { return nil }
        let title = String((message["title"] as? String ?? "").prefix(512))
        let body = String((message["body"] as? String ?? "").prefix(8000))
        var parts = URLComponents()
        parts.scheme = "scrollable"
        parts.host = "capture"
        parts.queryItems = [.init(name: "url", value: source.absoluteString)]
        if !title.isEmpty { parts.queryItems?.append(.init(name: "title", value: title)) }
        if !body.isEmpty { parts.queryItems?.append(.init(name: "body", value: body)) }
        return parts.url
    }

    static func containingApp(_ bundle: URL) -> URL? {
        guard bundle.lastPathComponent == "ScrollableSafari.appex",
              bundle.deletingLastPathComponent().lastPathComponent == "PlugIns" else { return nil }
        let contents = bundle.deletingLastPathComponent().deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        guard contents.lastPathComponent == "Contents", app.pathExtension == "app" else { return nil }
        return app
    }

    private static func reply(_ context: NSExtensionContext, error: String?) {
        let item = NSExtensionItem()
        item.userInfo = [SFExtensionMessageKey: error.map { ["ok": false, "error": $0] } ?? ["ok": true]]
        context.completeRequest(returningItems: [item])
    }
}
