import CryptoKit
import Foundation

struct UpdateVersion: Comparable, CustomStringConvertible {
    private let numbers: [Int]
    private let preview: Int?

    init?(_ tag: String) {
        let value = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let halves = value.components(separatedBy: "-preview.")
        let parts = halves[0].split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard parts.count == 3, numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
              parts.map(String.init) == numbers.map(String.init), halves.count <= 2 else { return nil }
        if halves.count == 2 {
            guard let value = Int(halves[1]), value > 0, String(value) == halves[1] else { return nil }
            preview = value
        } else {
            preview = nil
        }
        self.numbers = numbers
    }

    static func installed(in bundle: Bundle = .main) -> Self? {
        guard let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else { return nil }
        guard let preview = Self("\(version)-preview.\(build)") else { return nil }
        guard let tag = bundle.object(forInfoDictionaryKey: "ScrollableReleaseTag") as? String else { return preview }
        guard let release = Self(tag), release == preview || release.description == version else { return nil }
        return release
    }

    var description: String {
        numbers.map(String.init).joined(separator: ".") + (preview.map { "-preview.\($0)" } ?? "")
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.numbers != rhs.numbers { return lhs.numbers.lexicographicallyPrecedes(rhs.numbers) }
        switch (lhs.preview, rhs.preview) {
        case let (left?, right?): return left < right
        case (_?, nil): return true
        default: return false
        }
    }
}

struct UpdateRelease {
    let version: UpdateVersion
    let notes: URL
    let artifact: Artifact?
    let title: String?
    let publishedAt: Date?
    let body: String?

    struct Artifact {
        let url: URL
        let filename: String
        let size: Int
        let digest: String
    }

    private struct Published: Decodable {
        let tag_name: String
        let draft: Bool
        let assets: [Asset]
        let name: String?
        let published_at: Date?
        let body: String?
    }

    private struct Asset: Decodable {
        let name: String
        let size: Int
        let digest: String?
        let browser_download_url: URL
    }

    static func newer(than installed: UpdateVersion, from data: Data, releaseRoot: URL) throws -> Self? {
        try latest(from: data, releaseRoot: releaseRoot).flatMap { $0.version > installed ? $0 : nil }
    }

    static func latest(from data: Data, releaseRoot: URL) throws -> Self? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let releases = try decoder.decode([Published].self, from: data)
        return releases.compactMap { release -> Self? in
            guard !release.draft, let version = UpdateVersion(release.tag_name) else { return nil }
            let root = releaseRoot.appendingPathComponent("download").appendingPathComponent(release.tag_name)
            let artifacts = release.assets.compactMap { asset -> Artifact? in
                guard asset.name == "Palette-macOS-universal.zip"
                        || asset.name == "Palette-\(version)-universal.zip"
                        || asset.name == "Scrollable-macOS-universal.zip"
                        || asset.name == "Scrollable-\(version)-universal.zip",
                      asset.browser_download_url == root.appendingPathComponent(asset.name),
                      (1...UpdateClient.artifactLimit).contains(asset.size),
                      let digest = asset.digest, digest.hasPrefix("sha256:") else { return nil }
                let hash = String(digest.dropFirst(7))
                guard hash.utf8.count == 64,
                      hash.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
                return Artifact(url: asset.browser_download_url, filename: asset.name, size: asset.size, digest: hash)
            }
            let artifact = artifacts.first { $0.filename.hasPrefix("Palette-") } ?? artifacts.first
            let notes = releaseRoot.appendingPathComponent("tag").appendingPathComponent(release.tag_name)
            return Self(version: version, notes: notes, artifact: artifact,
                        title: release.name, publishedAt: release.published_at, body: release.body)
        }.max { $0.version < $1.version }
    }
}

enum UpdateFailure: LocalizedError {
    case http(Int), response, length, digest, zip, redirect, version

    var errorDescription: String? {
        switch self {
        case .http(let status): return "GitHub returned HTTP \(status). Try again later."
        case .response: return "The update server returned an unexpected response."
        case .length: return "The download size did not match the release metadata."
        case .digest: return "The download failed SHA-256 verification."
        case .zip: return "The downloaded file is not a ZIP archive."
        case .redirect: return "The update server redirected to an unexpected address."
        case .version: return "The running build has no usable release version."
        }
    }
}

struct UpdateClient {
    static let artifactLimit = 128 * 1024 * 1024
    static let api = URL(string: "https://api.github.com/repos/thekozugroup/Scrollable/releases?per_page=30")!
    static let releases = URL(string: "https://github.com/thekozugroup/Scrollable/releases")!

    let apiURL: URL
    let releaseRoot: URL
    let downloadRedirect: @Sendable (URL) -> Bool

    init(apiURL: URL = Self.api, releaseRoot: URL = Self.releases,
         downloadRedirect: @escaping @Sendable (URL) -> Bool = Self.githubDownloadRedirect) {
        self.apiURL = apiURL
        self.releaseRoot = releaseRoot
        self.downloadRedirect = downloadRedirect
    }

    static let githubDownloadRedirect: @Sendable (URL) -> Bool = { url in
        url.scheme == "https" && url.user == nil && url.password == nil && url.port == nil
            && ["release-assets.githubusercontent.com", "objects.githubusercontent.com"].contains(url.host ?? "")
    }

    func check(installed: UpdateVersion) async throws -> UpdateRelease? {
        try await latest(installed: installed).flatMap { $0.version > installed ? $0 : nil }
    }

    func latest(installed: UpdateVersion) async throws -> UpdateRelease? {
        let session = session(redirect: { _ in false })
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Palette/\(installed)", forHTTPHeaderField: "User-Agent")
        let stream = try await bytes(for: request, in: session)
        var data = Data()
        for try await byte in stream {
            guard data.count < 2 * 1024 * 1024 else { throw UpdateFailure.response }
            data.append(byte)
        }
        return try UpdateRelease.latest(from: data, releaseRoot: releaseRoot)
    }

    /// Writes only to a fresh file in a caller-owned staging directory.
    func download(_ artifact: UpdateRelease.Artifact, to staging: URL) async throws {
        let session = session(redirect: downloadRedirect)
        defer { session.invalidateAndCancel() }
        let stream = try await bytes(for: URLRequest(url: artifact.url), in: session)
        guard !FileManager.default.fileExists(atPath: staging.path),
              FileManager.default.createFile(atPath: staging.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: staging) } }
        let file = try FileHandle(forWritingTo: staging)
        defer { try? file.close() }
        var hash = SHA256()
        var chunk = Data()
        var size = 0
        for try await byte in stream {
            size += 1
            guard size <= artifact.size else { throw UpdateFailure.length }
            chunk.append(byte)
            if size == 4 && chunk != Data([0x50, 0x4B, 0x03, 0x04]) { throw UpdateFailure.zip }
            if chunk.count == 64 * 1024 {
                hash.update(data: chunk)
                try file.write(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        guard size == artifact.size else { throw UpdateFailure.length }
        guard size >= 4 else { throw UpdateFailure.zip }
        hash.update(data: chunk)
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == artifact.digest else { throw UpdateFailure.digest }
        try Task.checkCancellation()
        try file.write(contentsOf: chunk)
        try file.synchronize()
        complete = true
    }

    private func session(redirect: @escaping @Sendable (URL) -> Bool) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 180
        return URLSession(configuration: configuration, delegate: UpdateRedirect(allow: redirect), delegateQueue: nil)
    }

    private func bytes(for request: URLRequest, in session: URLSession) async throws -> URLSession.AsyncBytes {
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw UpdateFailure.response }
        if (300..<400).contains(response.statusCode) { throw UpdateFailure.redirect }
        guard response.statusCode == 200 else { throw UpdateFailure.http(response.statusCode) }
        return bytes
    }
}

private final class UpdateRedirect: NSObject, URLSessionTaskDelegate {
    let allow: @Sendable (URL) -> Bool

    init(allow: @escaping @Sendable (URL) -> Bool) { self.allow = allow }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url.map(allow) == true ? request : nil)
    }
}
