import Foundation
import ImageIO
import SwiftUI

struct SocialCapture: Identifiable {
    let id = UUID()
    let url: URL
    let handle: String
    let photos: [URL]

    init?(route: URL) {
        guard route.absoluteString.utf8.count <= 16_384,
              let route = URLComponents(url: route, resolvingAgainstBaseURL: false),
              route.scheme == "scrollable", route.host == "social", route.path.isEmpty,
              route.user == nil, route.password == nil, route.port == nil, route.fragment == nil,
              let fields = route.queryItems, fields.allSatisfy({ ["url", "image"].contains($0.name) }),
              fields.filter({ $0.name == "url" }).count == 1,
              let value = fields.first(where: { $0.name == "url" })?.value,
              let source = URLComponents(string: value), source.scheme == "https",
              source.host == "x.com", source.port == nil, source.user == nil, source.password == nil,
              source.query == nil, source.fragment == nil, source.percentEncodedPath == source.path,
              source.path.range(of: #"^/[A-Za-z0-9_]{1,15}/status/[0-9]{1,30}$"#, options: .regularExpression) != nil,
              let url = source.url, let handle = source.path.split(separator: "/").first else { return nil }
        let images = fields.filter { $0.name == "image" }
        guard (1...16).contains(images.count) else { return nil }
        let photos = images.compactMap { field in field.value.flatMap(Self.photo) }
        guard photos.count == images.count, Set(photos).count == photos.count else { return nil }
        self.url = url
        self.handle = "@" + handle
        self.photos = photos
    }

    private static func photo(_ raw: String) -> URL? {
        guard raw.utf8.count <= 2048, let url = URLComponents(string: raw),
              url.scheme == "https", url.host == "pbs.twimg.com", url.port == nil,
              url.user == nil, url.password == nil, url.fragment == nil, url.percentEncodedPath == url.path,
              url.path.range(of: #"^/media/[A-Za-z0-9_-]+(\.(jpe?g|png|gif|webp))?$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let query = url.queryItems ?? []
        guard Set(query.map(\.name)).count == query.count else { return nil }
        for item in query {
            guard let value = item.value else { return nil }
            switch item.name {
            case "format":
                guard ["jpg", "jpeg", "png", "gif", "webp"].contains(value.lowercased()) else { return nil }
            case "name":
                guard value.range(of: #"^(orig|large|medium|small|[0-9]{1,4}x[0-9]{1,4})$"#, options: .regularExpression) != nil else { return nil }
            default: return nil
            }
        }
        guard url.path.contains(".") || query.contains(where: { $0.name == "format" }) else { return nil }
        return url.url
    }

    func saveMedia(to vault: URL) async throws -> SaveResult {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Scrollable-Social-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        var bytesLeft = 128 * 1024 * 1024
        var files: [[String: String]] = []
        for (index, photo) in photos.enumerated() {
            try Task.checkCancellation()
            let limit = min(bytesLeft, 32 * 1024 * 1024)
            guard limit > 0 else { throw LibraryFailure("The post exceeds the media size limit.") }
            let (bytes, response) = try await session.bytes(for: URLRequest(url: photo), delegate: NoRedirects())
            guard let response = response as? HTTPURLResponse, response.url == photo,
                  response.statusCode == 200, response.expectedContentLength <= Int64(limit),
                  let mime = response.mimeType, let ext = Self.imageFormat[mime.lowercased()] else {
                throw LibraryFailure("A photo could not be downloaded as an image.")
            }
            let file = root.appendingPathComponent("Photo \(index + 1).\(ext)")
            guard FileManager.default.createFile(atPath: file.path, contents: nil) else {
                throw LibraryFailure("Could not create a temporary media file.")
            }
            let output = try FileHandle(forWritingTo: file)
            defer { try? output.close() }
            var data = Data()
            var count = 0
            for try await byte in bytes {
                count += 1
                guard count <= limit else { throw LibraryFailure("The post exceeds the media size limit.") }
                data.append(byte)
                if data.count == 64 * 1024 {
                    try Task.checkCancellation()
                    try output.write(contentsOf: data)
                    data.removeAll(keepingCapacity: true)
                }
            }
            guard count > 0 else { throw LibraryFailure("A photo was empty.") }
            try output.write(contentsOf: data)
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), CGImageSourceGetCount(source) > 0,
                  CGImageSourceGetStatus(source) == .statusComplete else {
                throw LibraryFailure("A downloaded photo could not be read.")
            }
            bytesLeft -= count
            files.append(["path": file.path, "kind": "image"])
        }
        try Task.checkCancellation()
        let result = try await VaultRPC.call("save_social_post", [
            "source_url": url.absoluteString, "handle": handle, "assets": files
        ], vault: vault)
        return try JSONDecoder().decode(SaveResult.self, from: result)
    }

    struct SaveResult: Decodable {
        let capture_ids: [String]
        let added: Int
        let reused: Int
    }

    private static let imageFormat = ["image/jpeg": "jpg", "image/png": "png", "image/gif": "gif", "image/webp": "webp"]

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}

struct SocialCaptureReview: View {
    let capture: SocialCapture
    let model: LibraryModel
    @State private var vault: URL
    @State private var library: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var operation: Task<Void, Never>?
    @State private var result: SocialCapture.SaveResult?
    @State private var error: String?

    @MainActor init(capture: SocialCapture, model: LibraryModel) {
        self.capture = capture
        self.model = model
        _vault = State(initialValue: model.vault)
        _library = State(initialValue: model.spaceDragLibrary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save X Post").font(.title2.weight(.semibold))
            Text(capture.handle)
            Text(capture.url.absoluteString).textSelection(.enabled).foregroundStyle(.secondary)
            if let result {
                Text(result.added == 0 ? "Already saved." : "Saved \(result.added) photos.")
                if result.reused > 0 && result.added > 0 { Text("\(result.reused) already saved.") }
            } else {
                Text("\(capture.photos.count) \(capture.photos.count == 1 ? "photo" : "photos") available.")
                DisclosureGroup("Photo URLs") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(capture.photos, id: \.self) { photo in
                                Text(photo.absoluteString).lineLimit(2).textSelection(.enabled)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxHeight: 140)
                }
            }
            if operation != nil { ProgressView().controlSize(.small) }
            if let error { Text(error).foregroundStyle(.red) }
            HStack {
                Button(result == nil ? "Cancel" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if result == nil {
                    Button("Save Link") { save(media: false) }.keyboardShortcut("l")
                    Button("Save Photos") { save(media: true) }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 435)
        .disabled(operation != nil)
        .interactiveDismissDisabled(operation != nil)
    }

    private func save(media: Bool) {
        guard operation == nil else { return }
        guard model.vault == vault, model.spaceDragLibrary == library else {
            error = "The active library changed. Open the post again."
            return
        }
        error = nil
        operation = Task {
            defer { operation = nil }
            do {
                if media {
                    result = try await capture.saveMedia(to: vault)
                    if model.vault == vault, model.spaceDragLibrary == library { model.refreshStacks() }
                } else {
                    try await model.persistDraft(["title": capture.handle, "kind": "link", "url": capture.url.absoluteString], id: nil)
                    dismiss()
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}
