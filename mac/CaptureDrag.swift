import SwiftUI
import UniformTypeIdentifiers

/// Only the originating process needs the private IDs used by stacks and Spaces.
struct CaptureDrag: Identifiable, Transferable {
    let id: String
    let payload: Data?
    let file: URL?
    let link: URL?
    let text: String?

    init(_ capture: Capture, vault: URL, payload: Data? = nil) {
        id = capture.id
        self.payload = payload
        file = capture.file.flatMap { path in
            let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : URL(string: path)
            return url.flatMap { Self.original($0, vault: vault) }
        }
        link = file == nil ? capture.url.flatMap(URL.init(string:)).flatMap { ContentExtraction.isWebURL($0) ? $0 : nil } : nil
        text = capture.file == nil && link == nil && !capture.body.isEmpty ? capture.body : nil
    }

    static func original(_ url: URL, vault: URL) -> URL? {
        let files = vault.resolvingSymlinksInPath().appendingPathComponent("files", isDirectory: true)
        guard url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost",
              url.resolvingSymlinksInPath().deletingLastPathComponent().path == files.path,
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isSymbolicLink == false, values.isRegularFile == true else { return nil }
        return url
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: LibraryStackTransfer.type) { item in
            item.payload ?? Data()
        }
        .visibility(.ownProcess)
        .exportingCondition { $0.payload != nil }
        DataRepresentation(exportedContentType: .fileURL) { item in
            Data((item.file?.absoluteString ?? "").utf8)
        }
        .exportingCondition { $0.file != nil }
        .suggestedFileName { $0.file?.lastPathComponent }
        DataRepresentation(exportedContentType: .url) { item in
            Data((item.link?.absoluteString ?? "").utf8)
        }
        .exportingCondition { $0.link != nil }
        DataRepresentation(exportedContentType: .utf8PlainText) { item in
            Data((item.text ?? "").utf8)
        }
        .exportingCondition { $0.text != nil }
    }
}

extension View {
    @ViewBuilder
    func captureDrag(id: String, items: @escaping () -> [CaptureDrag]) -> some View {
        if #available(macOS 26, *) {
            self.draggable(containerItemID: id)
                .dragContainer(for: CaptureDrag.self) { (_: [String]) in items() }
                .dragConfiguration(.init(operationsOutsideApp: .init(allowCopy: true, allowMove: false, allowDelete: false)))
        } else {
            self.onDrag {
                let captures = items()
                guard let item = captures.first(where: { $0.id == id }) else { return NSItemProvider() }
                let provider = NSItemProvider()
                provider.register(item)
                return provider
            }
        }
    }
}
