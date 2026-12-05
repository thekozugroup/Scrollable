import CryptoKit
import Foundation

struct SearchFeatureCache {
    let directory: URL

    init(vault: URL, namespace: String, root: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) {
        let vaultKey = Self.digest(vault.resolvingSymlinksInPath().standardizedFileURL.path)
        directory = root.appendingPathComponent(vaultKey).appendingPathComponent(namespace)
    }

    func read(id: String, fingerprint: String) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: entry(id)) else { return nil }
        defer { try? handle.close() }
        let limit = 256 * 1024
        guard let data = try? handle.read(upToCount: limit + 1), data.count <= limit else { return nil }
        let header = Data((fingerprint + "\n").utf8)
        guard data.starts(with: header) else { return nil }
        return Data(data.dropFirst(header.count))
    }

    func write(_ data: Data, id: String, fingerprint: String) {
        guard data.count < 250 * 1024 else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            var entry = Data((fingerprint + "\n").utf8)
            entry.append(data)
            try entry.write(to: self.entry(id), options: .atomic)
        } catch {
            // Search remains available when the system clears or denies access to its caches.
        }
    }

    private func entry(_ id: String) -> URL {
        directory.appendingPathComponent(Self.digest(id))
    }

    static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

#if !SCROLLABLE_MEANING_HELPER
enum LocalSearchPages {
    static let pageSize = 24

    static func page(vault: URL, offset: Int, filters: [String: Any] = [:]) async throws -> [Capture] {
        try Task.checkCancellation()
        var args = filters
        args["limit"] = pageSize
        args["offset"] = offset
        if args["sort"] == nil { args["sort"] = "oldest" }
        let data = try await VaultRPC.call("list", args, vault: vault)
        try Task.checkCancellation()
        return try JSONDecoder().decode([Capture].self, from: data)
    }
}

#endif

struct RankedSearchResults<Value> {
    let limit: Int
    private var entries: [(id: String, distance: Double, preferred: Bool, value: Value)] = []

    init(limit: Int) { self.limit = limit }

    mutating func insert(_ value: Value, id: String, distance: Double, preferred: Bool = false) {
        guard distance.isFinite, !entries.contains(where: { $0.id == id }) else { return }
        let index = entries.firstIndex {
            if $0.distance != distance { return $0.distance > distance }
            if $0.preferred != preferred { return preferred }
            return $0.id > id
        } ?? entries.count
        guard index < limit else { return }
        entries.insert((id, distance, preferred, value), at: index)
        if entries.count > limit { entries.removeLast() }
    }

    var values: [Value] { entries.map(\.value) }
}
