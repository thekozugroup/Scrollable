import AppKit
import SafariServices

@MainActor
final class CaptureService: NSObject {
    static let chromeCapturePreference = "capture.acceptChromeExtension"
    static let safariSettingsHelp = "Open Safari Settings → Extensions to check whether Save to Scrollable is available."
    private let model: LibraryModel
    private let openLibrary: () -> Void

    init(model: LibraryModel, openLibrary: @escaping () -> Void) {
        self.model = model
        self.openLibrary = openLibrary
    }

    static func allowsBrowserCapture(_ url: URL, chromeEnabled: Bool) -> Bool {
        url.path != "/chrome" || chromeEnabled
    }

    static func openSafariExtensionSettings(onFailure: @escaping @MainActor () -> Void) {
        SFSafariApplication.showPreferencesForExtension(withIdentifier: "org.thekozugroup.Scrollable.Safari") { error in
            guard error != nil else { return }
            Task { @MainActor in onFailure() }
        }
    }

    static func immediateDraft(from url: URL) -> [String: Any]? {
        guard url.scheme?.lowercased() == "scrollable", url.host == "new", url.path.isEmpty,
              url.fragment == nil, url.user == nil, url.password == nil, url.port == nil,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }

        var parameters: [String: String] = [:]
        for item in items where ["url", "content", "title", "tags"].contains(item.name) {
            guard parameters[item.name] == nil, let value = item.value, value.utf8.count <= 16_384 else { return nil }
            parameters[item.name] = value
        }

        var fields: [String: Any]
        if let raw = parameters["url"], parameters["content"] == nil,
           let source = LibraryClipboard.webURL(raw) {
            fields = ["url": source.absoluteString]
        } else if let body = parameters["content"], parameters["url"] == nil,
                  !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fields = ["kind": "note", "body": body]
        } else {
            return nil
        }
        if let title = parameters["title"], !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fields["title"] = title
        }
        if let tags = parameters["tags"] {
            fields["tags"] = tags.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return fields
    }

    @objc func saveInScrollable(_ pasteboard: NSPasteboard,
                                userData: String?,
                                error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        let files = urls.filter(\.isFileURL)
        if !files.isEmpty {
            openLibrary()
            model.importFiles(files)
            return
        }

        let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let url = urls.first(where: ContentExtraction.isWebURL) ?? URL(string: text).flatMap({ ContentExtraction.isWebURL($0) ? $0 : nil }) {
            model.incomingDraft = ["kind": "link", "url": url.absoluteString, "title": url.host ?? url.absoluteString]
        } else if !text.isEmpty {
            model.incomingDraft = ["kind": "quote", "body": text, "title": String(text.prefix(80))]
        } else {
            error.pointee = "Select text, a web link, or a file to save in Scrollable."
            return
        }
        openLibrary()
    }
}
