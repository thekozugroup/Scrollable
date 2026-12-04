import Foundation
import UniformTypeIdentifiers

enum ShareDraft {
    @MainActor static func loadAttachment(_ items: [NSExtensionItem], in inbox: URL = SharedAttachment.inbox) async throws -> SharedAttachment? {
        let providers = items.flatMap { $0.attachments ?? [] }
        let single = items.count == 1 && providers.count == 1
        for provider in providers {
            let types = provider.registeredTypeIdentifiers.compactMap(UTType.init)
            if types.contains(.fileURL) {
                guard let file = await loadURL(provider), file.isFileURL else {
                    throw CocoaError(.fileReadUnknown)
                }
                try Task.checkCancellation()
                let attachment = try await Task.detached { try SharedAttachment.stage(file, directPDF: single, in: inbox) }.value
                if Task.isCancelled {
                    try? attachment.discard()
                    throw CancellationError()
                }
                return attachment
            }
            if let type = types.first(where: {
                $0.conforms(to: .data) && !$0.conforms(to: .text) && !$0.conforms(to: .url)
            }) {
                var name = provider.suggestedName
                if let ext = type.preferredFilenameExtension {
                    let base = name ?? "Attachment"
                    name = (base as NSString).pathExtension.isEmpty ? "\(base).\(ext)" : base
                }
                let attachment: SharedAttachment = try await withCheckedThrowingContinuation { continuation in
                    _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { file, error in
                        continuation.resume(with: Result {
                            guard let file else { throw error ?? CocoaError(.fileReadUnknown) }
                            // The provider may delete the file as soon as this callback returns.
                            return try SharedAttachment.stage(file, name: name, directPDF: single && type.conforms(to: .pdf), in: inbox)
                        })
                    }
                }
                if Task.isCancelled {
                    try? attachment.discard()
                    throw CancellationError()
                }
                return attachment
            }
        }
        return nil
    }

    @MainActor static func load(_ items: [NSExtensionItem]) async -> URL? {
        for item in items {
            var url: URL?
            var text = item.attributedContentText?.string
            let title = item.attributedTitle?.string
            for provider in item.attachments ?? [] {
                guard !Task.isCancelled else { return nil }
                if url == nil, provider.canLoadObject(ofClass: NSURL.self) {
                    if let candidate = await loadURL(provider), isWebURL(candidate) { url = candidate }
                }
                if text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false,
                   !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
                   provider.canLoadObject(ofClass: NSString.self) {
                    text = await loadText(provider)
                }
            }
            if let draft = makeURL(url: url, title: title, text: text) { return draft }
        }
        return nil
    }

    static func makeURL(url: URL?, title: String?, text: String?) -> URL? {
        let body = bounded(text, limit: 12_000)
        let inferredURL = body.flatMap { URL(string: $0) }.flatMap { isWebURL($0) ? $0 : nil }
        let source = url.flatMap { isWebURL($0) ? $0 : nil } ?? inferredURL
        let bodyText = inferredURL != nil && inferredURL == source ? nil : body
        guard source != nil || bodyText != nil else { return nil }

        var fields: [URLQueryItem] = []
        if let source {
            guard source.absoluteString.utf8.count <= 4_096 else { return nil }
            fields.append(URLQueryItem(name: "url", value: source.absoluteString))
        }
        let draftTitle = bounded(title, limit: 320) ?? source?.host ?? bodyText.map { String($0.prefix(80)) }
        if let draftTitle { fields.append(URLQueryItem(name: "title", value: draftTitle)) }
        if let bodyText { fields.append(URLQueryItem(name: "body", value: bodyText)) }

        var components = URLComponents()
        components.scheme = "scrollable"
        components.host = "capture"
        components.queryItems = fields
        return components.url
    }

    private static func bounded(_ value: String?, limit: Int) -> String? {
        guard let value else { return nil }
        let text = String(decoding: value.utf8.prefix(limit), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else { return false }
        return (scheme == "http" || scheme == "https") && url.user == nil && url.password == nil
    }

    private static func loadURL(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSURL.self) { value, _ in
                continuation.resume(returning: (value as? NSURL) as URL?)
            }
        }
    }

    private static func loadText(_ provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSString.self) { value, _ in
                continuation.resume(returning: (value as? NSString) as String?)
            }
        }
    }
}
