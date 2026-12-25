import CryptoKit
import Darwin
import Foundation

@main
enum SearchCacheFixture {
    static func main() throws {
        let scratch = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let root = scratch.appendingPathComponent("features-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let vault = scratch.appendingPathComponent("A")
        let cache = SearchFeatureCache(vault: vault, namespace: "images", root: root)
        let id = "fixture 🍋"
        let key = SearchFeatureCache.digest("abc")
        precondition(key == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let path = cache.directory.appendingPathComponent(SearchFeatureCache.digest(id))
        let row = (0..<768).map { Float(sin(Double($0))) / 17 }
        let matrix = [row, Array(row.reversed())]
        func unpack(_ data: Data, width: Int = 768, count: Int = 2) -> [[Float]]? {
            cache.vectors(from: data, id: id, fingerprint: key, dimension: width, maxRows: count,
                          legacy: { _ in nil })
        }
        precondition(cache.read(id: id, fingerprint: key) == nil)
        cache.writeVectors(matrix, id: id, fingerprint: key)
        let bytes = cache.read(id: id, fingerprint: key)!
        precondition(unpack(bytes) == matrix)
        precondition(unpack(Data([0, 1]) + bytes) == nil)
        precondition(unpack((Data([0, 1]) + bytes).dropFirst(2)) == matrix)
        precondition(unpack(bytes, width: 256) == nil && unpack(bytes, count: 1) == nil)
        precondition(unpack(bytes, width: 0) == nil && unpack(bytes, width: Int.max) == nil)
        precondition(unpack(bytes.dropLast()) == nil && unpack(bytes + Data([1])) == nil)
        var corrupt = bytes
        corrupt[80] ^= 1
        precondition(unpack(corrupt) == nil)
        precondition(cache.read(id: id, fingerprint: "changed") == nil)
        precondition(SearchFeatureCache(vault: scratch, namespace: "images", root: root).read(id: id, fingerprint: key) == nil)
        precondition(SearchFeatureCache(vault: vault, namespace: "text", root: root).read(id: id, fingerprint: key) == nil)
        for invalid: [[Float]] in [[], [[]], [[1], [1, 2]], [[.infinity]], [[.nan]], [Array(repeating: 1, count: 66_000)]] {
            cache.writeVectors(invalid, id: id, fingerprint: key)
            precondition(cache.read(id: id, fingerprint: key) == bytes)
        }

        let legacy = try JSONEncoder().encode(row)
        cache.write(legacy, id: id, fingerprint: key)
        let image = cache.vectors(from: cache.read(id: id, fingerprint: key)!, id: id, fingerprint: key,
                                  dimension: 768, maxRows: 1, legacy: {
            (try? JSONDecoder().decode([Float].self, from: $0)).map { [$0] }
        })
        let compact = cache.read(id: id, fingerprint: key)!
        precondition(image == [row] && unpack(compact) == [row] && compact.count < legacy.count)
        let old = try PropertyListEncoder().encode(matrix)
        cache.write(old, id: id, fingerprint: key)
        let text = cache.vectors(from: cache.read(id: id, fingerprint: key)!, id: id, fingerprint: key,
                                 dimension: 768, maxRows: 2, legacy: {
            try? PropertyListDecoder().decode([[Float]].self, from: $0)
        })
        precondition(text == matrix && cache.read(id: id, fingerprint: key) == bytes)
        precondition(cache.vectors(from: Data(), id: id, fingerprint: key, dimension: 1, maxRows: 1,
                                   legacy: { _ in [[.nan]] }) == nil)
        precondition(cache.vectors(from: Data(), id: id, fingerprint: key, dimension: 1, maxRows: 1,
                                   legacy: { _ in [[1, 2]] }) == nil)

        try Data(repeating: 0, count: 256 * 1024 + 1).write(to: path)
        precondition(cache.read(id: id, fingerprint: key) == nil)
        try FileManager.default.removeItem(at: path)
        let other = root.appendingPathComponent("original")
        try Data((key + "\nnot a cached vector").utf8).write(to: other)
        try FileManager.default.createSymbolicLink(at: path, withDestinationURL: other)
        precondition(cache.read(id: id, fingerprint: key) == nil)
        try FileManager.default.removeItem(at: path)
        precondition(mkfifo(path.path, 0o600) == 0)
        precondition(cache.read(id: id, fingerprint: key) == nil)
        print("Search cache passed. Image \(legacy.count) to \(compact.count) bytes, text \(old.count) to \(bytes.count) bytes.")
    }
}
