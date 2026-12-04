import AppKit
import UniformTypeIdentifiers

enum LinkCoverSource: String {
    static let preference = "library.linkCoverSource"
    case page, screenshot, custom

    var attachmentKind: String { "link_cover_" + rawValue }
    var label: String {
        switch self {
        case .page: return "Page image"
        case .screenshot: return "Website screenshot"
        case .custom: return "Custom image"
        }
    }

    static func supported(_ capture: Capture) -> Bool {
        ["link", "url", "article", "web"].contains(capture.kind.lowercased())
    }

    func image(in capture: Capture) -> String? {
        capture.attachments?.first { $0.kind == attachmentKind }?.fileURL?.path
    }

    static func image(in capture: Capture, preferred: Self) -> String? {
        let alternate: Self = preferred == .screenshot ? .page : .screenshot
        let override = capture.link_cover.flatMap(Self.init(rawValue:))
        return [override, .custom, preferred, alternate].compactMap { $0?.image(in: capture) }.first
    }

    static func chooseImage() -> URL? {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.image]
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.prompt = "Use Image"
        return picker.runModal() == .OK ? picker.url : nil
    }

    static func upload(_ url: URL) async throws -> Data {
        try await Task.detached(priority: .utility) {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            guard let data = InlineNoteImage.regularData(url), let png = InlineNoteImage.png(data) else {
                throw LibraryFailure("Choose a supported PNG, JPEG, TIFF, or HEIC image within 20 MiB.")
            }
            return png
        }.value
    }
}

enum LinkTitleVisibility: String {
    static let preference = "library.linkTitleVisibility"
    case automatic, always, hidden

    func visible(layoutShowsNames: Bool) -> Bool {
        self == .always || (self == .automatic && layoutShowsNames)
    }
}
