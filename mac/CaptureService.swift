import AppKit

@MainActor
final class CaptureService: NSObject {
    private let model: LibraryModel
    private let openLibrary: () -> Void

    init(model: LibraryModel, openLibrary: @escaping () -> Void) {
        self.model = model
        self.openLibrary = openLibrary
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
