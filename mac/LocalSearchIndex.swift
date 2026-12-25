import CryptoKit
import Darwin
import Foundation

struct SearchFeatureCache {
    let directory: URL
    private static let payloadLimit = 250 * 1024
    private static let floatLimit = (payloadLimit - 64) / MemoryLayout<Float>.size

    init(vault: URL, namespace: String, root: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) {
        let vaultKey = Self.digest(vault.resolvingSymlinksInPath().standardizedFileURL.path)
        directory = root.appendingPathComponent(vaultKey).appendingPathComponent(namespace)
    }

    func read(id: String, fingerprint: String) -> Data? {
        let fd = open(entry(id).path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        let limit = 256 * 1024
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= limit,
              let data = try? handle.read(upToCount: limit + 1), data.count == info.st_size else { return nil }
        let header = Data((fingerprint + "\n").utf8)
        guard data.starts(with: header) else { return nil }
        return Data(data.dropFirst(header.count))
    }

    func write(_ data: Data, id: String, fingerprint: String) {
        guard data.count < Self.payloadLimit else { return }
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

    private static let hex = Array("0123456789abcdef".utf8)

    static func digest(_ value: String) -> String {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(SHA256.byteCount * 2)
        for byte in SHA256.hash(data: Data(value.utf8)) {
            bytes.append(hex[Int(byte >> 4)])
            bytes.append(hex[Int(byte & 15)])
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // Cache only. Preserve the exact Float32 values used by Apple silicon and Intel.
    func writeVectors(_ vectors: [[Float]], id: String, fingerprint: String) {
        guard let width = vectors.first?.count, width > 0, width <= Self.floatLimit / vectors.count else { return }
        var data = Data("PV1 \(width)\n".utf8)
        data.reserveCapacity(data.count + width * vectors.count * MemoryLayout<Float>.size + SHA256.byteCount)
        for vector in vectors {
            guard vector.count == width, vector.allSatisfy(\.isFinite) else { return }
            vector.withUnsafeBytes { data.append(contentsOf: $0) }
        }
        let checksum = SHA256.hash(data: data)
        data.append(contentsOf: checksum)
        write(data, id: id, fingerprint: fingerprint)
    }

    func vectors(from data: Data, id: String, fingerprint: String, dimension: Int, maxRows: Int,
                 legacy: (Data) -> [[Float]]?) -> [[Float]]? {
        guard dimension > 0, dimension <= Self.floatLimit, maxRows > 0 else { return nil }
        let header = Data("PV1 \(dimension)\n".utf8)
        guard data.starts(with: header) else {
            guard !data.starts(with: "PV".utf8), let saved = legacy(data),
                  !saved.isEmpty, saved.count <= maxRows,
                  saved.allSatisfy({ $0.count == dimension && $0.allSatisfy(\.isFinite) }) else { return nil }
            // Replace a valid legacy JSON or plist entry only when it is used.
            writeVectors(saved, id: id, fingerprint: fingerprint)
            return saved
        }
        let stride = dimension * MemoryLayout<Float>.size
        let length = data.count - header.count - SHA256.byteCount
        guard length > 0, length.isMultiple(of: stride), length / stride <= maxRows,
              data.suffix(SHA256.byteCount).elementsEqual(SHA256.hash(data: data.dropLast(SHA256.byteCount))) else { return nil }
        var rows: [[Float]] = []
        for i in 0..<(length / stride) {
            let start = data.startIndex + header.count + i * stride
            var row = [Float](repeating: 0, count: dimension)
            _ = row.withUnsafeMutableBytes { data.copyBytes(to: $0, from: start..<(start + stride)) }
            guard row.allSatisfy(\.isFinite) else { return nil }
            rows.append(row)
        }
        return rows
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
