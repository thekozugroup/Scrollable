import Foundation
import ImageIO
import libxml2
import OSLog
import PDFKit
import UniformTypeIdentifiers
import Vision

enum ContentExtraction {
    static let byteLimit = 2 * 1024 * 1024
    static let normalizableImageTypes: Set<String> = [
        UTType.jpeg.identifier, UTType.png.identifier, UTType.tiff.identifier, UTType.bmp.identifier,
        UTType.heic.identifier, UTType.heif.identifier, UTType.webP.identifier, UTType.gif.identifier
    ]
    private static let codeExtensions: Set<String> = [
        "c", "cc", "cpp", "cs", "css", "go", "h", "hpp", "html", "java", "js", "json",
        "jsx", "kt", "php", "py", "rb", "rs", "sh", "sql", "swift", "toml", "ts", "tsx",
        "xml", "yaml", "yml", "zsh"
    ]

    static func fields(for file: URL, forcedKind: String? = nil, preserveUnsupportedImage: Bool = false) async throws -> [String: Any] {
        guard file.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey])
        guard values.isRegularFile == true else { throw CocoaError(.fileReadUnknown) }

        let kind = forcedKind ?? attachmentKind(for: file, type: values.contentType)
        var title = file.deletingPathExtension().lastPathComponent
        let body: String

        switch kind {
        case "pdf":
            guard let pdf = PDFDocument(url: file) else { throw CocoaError(.fileReadCorruptFile) }
            if let name = pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
               !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                title = name.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var pages: [String] = []
            var remaining = byteLimit
            // shortcut: Index up to 2 MiB of PDF text, revisit for page-level indexing.
            for index in 0..<pdf.pageCount where remaining > 0 {
                try Task.checkCancellation()
                if let page = pdf.page(at: index)?.string, !page.isEmpty {
                    let text = String(decoding: page.utf8.prefix(remaining), as: UTF8.self)
                    pages.append(text)
                    remaining -= text.utf8.count + 2
                }
            }
            body = pages.joined(separator: "\n\n")
        case "image":
            let type = values.contentType ?? UTType(filenameExtension: file.pathExtension)
            let preserve = preserveUnsupportedImage && type.map {
                !normalizableImageTypes.contains($0.identifier)
            } == true
            #if SCROLLABLE_PREVIEW_HELPER || SCROLLABLE_FIXTURE
            do { body = try recognizeText(in: file) }
            catch where preserve { body = "" }
            #else
            if let source = CGImageSourceCreateWithURL(file as CFURL, nil),
               CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 64
               ] as CFDictionary) != nil {
                body = boundedImageText(in: file)
            } else if preserve {
                body = ""
            } else {
                throw CocoaError(.fileReadCorruptFile)
            }
            #endif
        case "markdown", "text", "code":
            body = try readText(file)
        default:
            body = ""
        }

        return ["title": title, "kind": kind, "body": body, "file": file.path]
    }

    static func attachmentKind(for file: URL, type: UTType? = nil) -> String {
        let ext = file.pathExtension.lowercased()
        let type = type ?? UTType(filenameExtension: ext)
        if type?.conforms(to: .pdf) == true { return "pdf" }
        if type?.conforms(to: .image) == true { return "image" }
        if type?.conforms(to: .audio) == true { return "audio" }
        if type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true { return "video" }
        if ["md", "markdown", "mdown"].contains(ext) { return "markdown" }
        if codeExtensions.contains(ext) || type?.conforms(to: .sourceCode) == true { return "code" }
        if type?.conforms(to: .text) == true { return "text" }
        return "file"
    }

    struct WebArticle {
        let sourceURL: URL
        let finalURL: URL
        let title: String
        let body: String
        let imageURL: URL?

        var automaticImageURL: URL? {
            imageURL.flatMap { ContentExtraction.allowsWebNavigation(from: finalURL, to: $0) ? $0 : nil }
        }

        func readerFields(source: String) -> [String: Any] {
            ["source_url": source, "final_url": finalURL.absoluteString, "text": body]
        }

        var fields: [String: Any] {
            ["title": title, "kind": "link", "body": body, "url": sourceURL.absoluteString]
        }
    }

    static func fields(forLink url: URL) async throws -> [String: Any] {
        try await webArticle(from: url).fields
    }

    static func webArticle(from url: URL) async throws -> WebArticle {
        let (data, response) = try await webPage(from: url)
        let finalURL = response.url ?? url
        let isHTML = response.mimeType?.lowercased() != "text/plain"
        let fallbackTitle = finalURL.host ?? finalURL.absoluteString
        let result = try isHTML ? article(from: data, encoding: response.textEncodingName, fallbackTitle: fallbackTitle) :
            (fallbackTitle, normalize(decode(data, encoding: response.textEncodingName)), nil)
        guard !result.1.isEmpty else { throw URLError(.zeroByteResource) }
        let imageURL = result.2.flatMap { URL(string: $0, relativeTo: finalURL)?.absoluteURL }
            .flatMap { isWebURL($0) ? $0 : nil }
        return WebArticle(sourceURL: url, finalURL: finalURL, title: result.0, body: result.1, imageURL: imageURL)
    }

    static func webPage(from url: URL, allowRedirects: Bool = true) async throws -> (Data, HTTPURLResponse) {
        try await download(from: url, allowRedirects: allowRedirects,
                           accept: "text/html, application/xhtml+xml, text/plain", limit: byteLimit) {
            ["text/html", "application/xhtml+xml", "text/plain"].contains($0)
        }
    }

    #if !SCROLLABLE_PREVIEW_HELPER
    static func webImage(from url: URL) async throws -> Data {
        let (data, _) = try await download(from: url, allowRedirects: true,
                                           accept: "image/*", limit: InlineNoteImage.maxBytes) {
            $0.hasPrefix("image/")
        }
        guard let png = InlineNoteImage.png(data) else { throw URLError(.cannotDecodeContentData) }
        return png
    }
    #endif

    private static func download(from url: URL, allowRedirects: Bool, accept: String, limit: Int,
                                 accepts: (String) -> Bool) async throws -> (Data, HTTPURLResponse) {
        guard isWebURL(url) else { throw URLError(.unsupportedURL) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        request.setValue(accept, forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request, delegate: WebRedirects(source: url, allow: allowRedirects))
        guard let response = response as? HTTPURLResponse,
              let finalURL = response.url, allowsWebNavigation(from: url, to: finalURL),
              allowRedirects || finalURL == url,
              (200..<300).contains(response.statusCode), !isAttachment(response) else { throw URLError(.badServerResponse) }

        guard let mime = response.mimeType?.lowercased(), accepts(mime) else { throw URLError(.cannotDecodeContentData) }
        guard response.expectedContentLength <= Int64(limit) else { throw URLError(.dataLengthExceedsMaximum) }

        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return (data, response)
    }

    static func allowsWebNavigation(from source: URL, to target: URL) -> Bool {
        guard isWebURL(source), isWebURL(target),
              source.host?.lowercased() == target.host?.lowercased() else { return false }
        let sourceHTTPS = source.scheme?.lowercased() == "https"
        let targetHTTPS = target.scheme?.lowercased() == "https"
        let sourcePort = source.port ?? (sourceHTTPS ? 443 : 80)
        let targetPort = target.port ?? (targetHTTPS ? 443 : 80)
        return (sourceHTTPS == targetHTTPS && sourcePort == targetPort)
            || (!sourceHTTPS && sourcePort == 80 && targetHTTPS && targetPort == 443)
    }

    static func isAttachment(_ response: HTTPURLResponse) -> Bool {
        response.value(forHTTPHeaderField: "Content-Disposition")?
            .split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "attachment"
    }

    static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else { return false }
        return (scheme == "http" || scheme == "https") && url.user == nil && url.password == nil
    }

    static func readText(_ file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        // shortcut: Read the first 2 MiB of text, revisit for a paged reader.
        return decode(try handle.read(upToCount: byteLimit) ?? Data(), encoding: nil)
    }

    #if SCROLLABLE_PREVIEW_HELPER || SCROLLABLE_FIXTURE
    private static func recognizeText(in file: URL) throws -> String {
        // shortcut: OCR the first frame at up to 4096 pixels, revisit for multipage images or tiny text.
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096
              ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }

        let request = VNRecognizeTextRequest()
        // Vision's accurate model stalled while compiling on macOS 27.2.
        request.recognitionLevel = .fast
        request.revision = VNRecognizeTextRequestRevision1
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
    #else
    private static func boundedImageText(in file: URL) -> String {
        let logger = Logger(subsystem: "org.thekozugroup.Scrollable", category: "CaptureOCR")
        let process = Process()
        let output = Pipe()
        process.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/scrollable-preview")
        // Match the text-extraction budget for agent submissions.
        process.arguments = ["--extract-text", "image", file.path, "3000"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() }
        catch {
            logger.error("Unable to start the image text helper.")
            return ""
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            logger.error("Image text extraction stopped with status \(process.terminationStatus).")
            return ""
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
    #endif

    private static func decode(_ data: Data, encoding: String?) -> String {
        if let encoding {
            let cfEncoding = CFStringConvertIANACharSetNameToEncoding(encoding as CFString)
            if cfEncoding != kCFStringEncodingInvalidId,
               let text = String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))) {
                return text
            }
        }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) { return text }
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return String(decoding: data.dropFirst(3), as: UTF8.self)
        }
        return String(data: data, encoding: .utf8) ??
            String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
    }

    private static func article(from data: Data, encoding: String?, fallbackTitle: String) throws -> (String, String, String?) {
        // A static HTML parser with network access disabled preserves semantic HTML elements.
        let utf8 = encoding != nil || String(data: data, encoding: .utf8) != nil
        let html = utf8 ? Data(decode(data, encoding: encoding).utf8) : data
        let options = HTML_PARSE_NONET.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue
        let document = html.withUnsafeBytes { bytes in
            htmlReadMemory(bytes.baseAddress?.assumingMemoryBound(to: CChar.self), Int32(bytes.count),
                           nil, utf8 ? "UTF-8" : nil, Int32(options))
        }
        guard let document else { throw URLError(.cannotDecodeContentData) }
        defer { xmlFreeDoc(document) }

        var title = ""
        var body = ""
        var main = ""
        let root = xmlDocGetRootElement(document)
        collect(from: root, text: &body, title: &title, main: &main)
        // shortcut: Prefer semantic article and main elements, revisit for site-specific boilerplate.
        let article = normalize(main)
        title = normalize(title)
        return (title.isEmpty ? fallbackTitle : title, article.isEmpty ? normalize(body) : article, imageMetadata(root))
    }

    private static func imageMetadata(_ root: xmlNodePtr?) -> String? {
        func name(_ node: xmlNodePtr) -> String? { node.pointee.name.map { String(cString: $0) } }
        func attribute(_ node: xmlNodePtr, _ key: String) -> String? {
            guard let bytes = xmlGetProp(node, key) else { return nil }
            defer { xmlFree(bytes) }
            return String(cString: bytes)
        }
        var section = root?.pointee.children
        while let node = section, name(node) != "head" { section = node.pointee.next }
        var meta = section?.pointee.children
        var fallback: String?
        while let node = meta {
            meta = node.pointee.next
            guard name(node) == "meta", let field = (attribute(node, "property") ?? attribute(node, "name"))?.lowercased(),
                  let content = attribute(node, "content")?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !content.isEmpty, content.utf8.count <= 4_096 else { continue }
            if field == "og:image" { return content }
            if fallback == nil, ["og:image:secure_url", "twitter:image"].contains(field) { fallback = content }
        }
        return fallback
    }

    private static let discardedElements: Set<String> = [
        "script", "style", "noscript", "template", "iframe", "object", "svg",
        "nav", "footer", "aside", "form"
    ]
    private static let blockElements: Set<String> = [
        "article", "blockquote", "br", "div", "h1", "h2", "h3", "h4", "h5", "h6",
        "li", "main", "p", "pre", "section", "td", "th", "tr"
    ]

    private static func collect(
        from first: xmlNodePtr?, text: inout String, title: inout String, main: inout String
    ) {
        var current = first
        while let node = current {
            current = node.pointee.next
            if node.pointee.type == XML_TEXT_NODE, let content = node.pointee.content {
                let value = String(cString: content)
                text += value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                continue
            }
            guard node.pointee.type == XML_ELEMENT_NODE, let name = node.pointee.name else { continue }
            let tag = String(cString: name)
            guard !discardedElements.contains(tag) else { continue }
            if tag == "title" {
                if title.isEmpty, let content = xmlNodeGetContent(node) {
                    title = String(cString: content)
                    xmlFree(content)
                }
                continue
            }
            if tag == "head" {
                var ignored = ""
                collect(from: node.pointee.children, text: &ignored, title: &title, main: &main)
                continue
            }
            if tag == "article" || tag == "main" {
                var candidate = ""
                collect(from: node.pointee.children, text: &candidate, title: &title, main: &main)
                if candidate.utf8.count > main.utf8.count { main = candidate }
                text += "\n" + candidate + "\n"
                continue
            }
            let block = blockElements.contains(tag)
            if block { text += "\n" }
            collect(from: node.pointee.children, text: &text, title: &title, main: &main)
            if block { text += "\n" }
        }
    }

    private static func normalize(_ string: String) -> String {
        string.split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    private final class WebRedirects: NSObject, URLSessionTaskDelegate {
        let source: URL
        let allow: Bool

        init(source: URL, allow: Bool) {
            self.source = source
            self.allow = allow
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            guard allow, let previous = response.url, let url = request.url,
                  ContentExtraction.allowsWebNavigation(from: source, to: url),
                  ContentExtraction.allowsWebNavigation(from: previous, to: url) else { return nil }
            return request
        }
    }
}
