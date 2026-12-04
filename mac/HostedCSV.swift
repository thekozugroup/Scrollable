import Foundation

struct HostedCSVAsset: Decodable {
    let url: String
    let kind: Kind

    var origin: String? {
        guard let parsed = URL(string: url), ContentExtraction.isWebURL(parsed),
              let components = URLComponents(url: parsed, resolvingAgainstBaseURL: false)
        else { return nil }
        var origin = URLComponents()
        origin.scheme = components.scheme?.lowercased()
        origin.host = components.host?.lowercased()
        origin.port = components.port
        return origin.string
    }

    enum Kind: String, Decodable {
        case note, asset

        var byteLimit: Int { self == .note ? 2 * 1_024 * 1_024 : 64 * 1_024 * 1_024 }
    }
}

enum HostedCSV {
    static func fetch(_ assets: [HostedCSVAsset], into folder: URL) async throws -> [String: String] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 45
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        // Keep the higher limit if multiple rows use this URL for different content.
        var limits: [String: Int] = [:]
        for asset in assets { limits[asset.url] = max(limits[asset.url] ?? 0, asset.kind.byteLimit) }

        var files: [String: String] = [:]
        var remaining = 256 * 1_024 * 1_024
        for (index, address) in limits.keys.sorted().enumerated() {
            try Task.checkCancellation()
            guard remaining > 0, let url = URL(string: address), ContentExtraction.isWebURL(url),
                  let limit = limits[address] else { continue }
            let destination = folder.appendingPathComponent(String(index), isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false,
                                                        attributes: [.posixPermissions: 0o700])
                let (file, count) = try await download(url, with: session, limit: min(remaining, limit), to: destination)
                files[address] = file.path
                remaining -= count
            } catch {
                try? FileManager.default.removeItem(at: destination)
                try Task.checkCancellation()
            }
        }
        return files
    }

    private static func download(_ url: URL, with session: URLSession, limit: Int, to folder: URL)
        async throws -> (URL, Int) {
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        let (bytes, response) = try await session.bytes(for: request, delegate: HostedCSVRedirects(source: url))
        guard let response = response as? HTTPURLResponse, let finalURL = response.url,
              ContentExtraction.allowsWebNavigation(from: url, to: finalURL),
              response.statusCode == 200 else { throw URLError(.badServerResponse) }
        guard response.expectedContentLength <= Int64(limit) else { throw URLError(.dataLengthExceedsMaximum) }
        let choices = [response.suggestedFilename, url.lastPathComponent]
        let filename = choices.compactMap { $0 }.first {
            !$0.isEmpty && $0 != "." && $0 != ".." && $0.utf8.count <= 255 &&
                !$0.contains("/") && !$0.contains("\\") && !$0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        } ?? "Download"
        let file = folder.appendingPathComponent(filename)
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: file)
        var chunk = Data()
        chunk.reserveCapacity(65_536)
        var count = 0
        do {
            for try await byte in bytes {
                guard count < limit else { throw URLError(.dataLengthExceedsMaximum) }
                chunk.append(byte)
                count += 1
                if chunk.count == 65_536 {
                    try handle.write(contentsOf: chunk)
                    chunk.removeAll(keepingCapacity: true)
                }
            }
            try handle.write(contentsOf: chunk)
            try handle.close()
        } catch {
            try? handle.close()
            throw error
        }
        return (file, count)
    }
}

private final class HostedCSVRedirects: NSObject, URLSessionTaskDelegate {
    let source: URL

    init(source: URL) { self.source = source }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if let url = request.url, ContentExtraction.allowsWebNavigation(from: source, to: url) {
            completionHandler(request)
        } else {
            completionHandler(nil)
        }
    }
}
