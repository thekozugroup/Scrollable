import Foundation
import libxml2

enum SocialPostDiscovery {
    private static let hosts: Set<String> = ["x.com", "www.x.com", "twitter.com", "www.twitter.com"]
    private static let imageFormats: Set<String> = ["jpg", "jpeg", "png", "gif", "webp"]

    static func normalizedPermalink(_ url: URL) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              let host = components.host?.lowercased(), hosts.contains(host),
              components.port == nil, components.user == nil, components.password == nil,
              components.percentEncodedPath.range(
                of: #"^/[A-Za-z0-9_]{1,15}/status/[0-9]{1,30}/?$"#, options: .regularExpression
              ) != nil else { return nil }
        let path = components.percentEncodedPath
        return URL(string: "https://x.com" + (path.hasSuffix("/") ? String(path.dropLast()) : path))
    }

    static func find(_ url: URL) async throws -> [String] {
        guard let source = normalizedPermalink(url) else { return [] }
        let (data, response) = try await ContentExtraction.webPage(from: source, allowRedirects: false)
        guard ["text/html", "application/xhtml+xml"].contains(response.mimeType?.lowercased() ?? "") else { return [] }
        return photos(in: data, source: source)
    }

    static func photos(in data: Data, source: URL) -> [String] {
        guard let canonical = normalizedPermalink(source), !data.isEmpty,
              data.count <= ContentExtraction.byteLimit else { return [] }
        let options = HTML_PARSE_NONET.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue
        let document = data.withUnsafeBytes { bytes in
            htmlReadMemory(bytes.baseAddress?.assumingMemoryBound(to: CChar.self), Int32(bytes.count),
                           nil, "UTF-8", Int32(options))
        }
        guard let document else { return [] }
        defer { xmlFreeDoc(document) }

        let nodes = elements(from: xmlDocGetRootElement(document))
        let articles = nodes.filter { tag($0) == "article" }
        guard articles.count <= 100 else { return [] }
        let prefix = canonical.path.lowercased() + "/photo/"
        var selected: (article: xmlNodePtr, numbered: [(Int, xmlNodePtr)])?
        for article in articles {
            var parent = article.pointee.parent
            while let node = parent, !isBoundary(node) { parent = node.pointee.parent }
            if parent != nil { continue }
            let links = elements(from: article.pointee.children).filter {
                tag($0) == "a" && owns($0, article: article)
            }
            guard links.count <= 200 else { return [] }
            var numbered: [(Int, xmlNodePtr)] = []
            for link in links {
                guard let href = attribute(link, "href"),
                      let target = URL(string: href, relativeTo: source)?.absoluteURL,
                      let parts = URLComponents(url: target, resolvingAgainstBaseURL: false),
                      parts.scheme?.lowercased() == "https", parts.host?.lowercased() == source.host?.lowercased(),
                      parts.port == nil, parts.user == nil, parts.password == nil,
                      parts.percentEncodedPath.lowercased().hasPrefix(prefix) else { continue }
                let suffix = parts.percentEncodedPath.dropFirst(prefix.count)
                guard parts.query == nil, parts.fragment == nil,
                      ["1", "2", "3", "4"].contains(suffix), let number = Int(suffix) else { return [] }
                numbered.append((number, link))
            }
            if numbered.isEmpty { continue }
            guard selected == nil else { return [] }
            selected = (article, numbered)
        }

        guard let (article, numbered) = selected else { return [] }
        var photos: [String] = []
        var assetIDs: Set<String> = []
        for (index, photo) in numbered.sorted(by: { $0.0 < $1.0 }).enumerated() {
            let (number, link) = photo
            // In the public HTML, an overlay anchor and the image branch share one tile div.
            guard number == index + 1, let wrapper = link.pointee.parent, tag(wrapper) == "div" else { return [] }
            let tile = elements(from: wrapper.pointee.children)
            let branches = tile.filter { $0.pointee.parent == wrapper }
            guard branches.count == 2,
                  let imageBranch = branches.first(where: { $0 != link }),
                  tag(imageBranch) == "div" else { return [] }
            guard !tile.contains(where: { tag($0) == "article" }),
                  tile.filter({ tag($0) == "a" }) == [link] else { return [] }
            let images = tile.filter { tag($0) == "img" }
            let branchImages = elements(from: imageBranch.pointee.children).filter { tag($0) == "img" }
            guard images == branchImages else { return [] }
            guard images.count == 1, let image = images.first, owns(image, article: article),
                  let src = attribute(image, "src"), let original = originalURL(src),
                  assetIDs.insert(original.deletingPathExtension().lastPathComponent).inserted else { return [] }
            photos.append(original.absoluteString)
        }
        return photos
    }

    private static func originalURL(_ raw: String) -> URL? {
        guard raw.utf8.count <= 4096,
              var parts = URLComponents(string: raw), parts.scheme?.lowercased() == "https",
              parts.host?.lowercased() == "pbs.twimg.com", parts.port == nil,
              parts.user == nil, parts.password == nil, parts.fragment == nil,
              parts.percentEncodedPath.range(
                of: #"^/media/[A-Za-z0-9_-]+(?:\.(?:jpe?g|png|gif|webp))?$"#,
                options: [.regularExpression, .caseInsensitive]
              ) != nil else { return nil }
        var format = (parts.path as NSString).pathExtension.lowercased()
        let items = parts.queryItems ?? []
        guard Set(items.map(\.name)).count == items.count else { return nil }
        for item in items {
            guard let value = item.value else { return nil }
            switch item.name {
            case "format":
                guard imageFormats.contains(value.lowercased()) else { return nil }
                if format.isEmpty { format = value.lowercased() }
            case "name":
                guard value.range(of: #"^(orig|large|medium|small|[0-9]{1,4}x[0-9]{1,4})$"#,
                                  options: .regularExpression) != nil else { return nil }
            default: return nil
            }
        }
        guard imageFormats.contains(format) else { return nil }
        parts.queryItems = items.filter { $0.name != "name" } + [URLQueryItem(name: "name", value: "orig")]
        return parts.url
    }

    private static func owns(_ element: xmlNodePtr, article: xmlNodePtr) -> Bool {
        var current: xmlNodePtr? = element
        while let node = current {
            if node == article { return true }
            if isBoundary(node) {
                return false
            }
            current = node.pointee.parent
        }
        return false
    }

    private static func isBoundary(_ node: xmlNodePtr) -> Bool {
        ["article", "blockquote", "template", "noscript", "iframe"].contains(tag(node)) ||
            ["quoteTweet", "card.wrapper"].contains(attribute(node, "data-testid") ?? "")
    }

    private static func elements(from first: xmlNodePtr?) -> [xmlNodePtr] {
        guard let first else { return [] }
        var pending = [first]
        var elements: [xmlNodePtr] = []
        while let node = pending.popLast() {
            if let next = node.pointee.next { pending.append(next) }
            guard node.pointee.type == XML_ELEMENT_NODE else { continue }
            elements.append(node)
            if let child = node.pointee.children { pending.append(child) }
        }
        return elements
    }

    private static func tag(_ node: xmlNodePtr) -> String {
        node.pointee.name.map { String(cString: $0) } ?? ""
    }

    private static func attribute(_ node: xmlNodePtr, _ name: String) -> String? {
        let value = name.withCString { xmlGetProp(node, UnsafeRawPointer($0).assumingMemoryBound(to: xmlChar.self)) }
        guard let value else { return nil }
        defer { xmlFree(value) }
        return String(cString: value)
    }
}
