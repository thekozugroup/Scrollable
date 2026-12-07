import CryptoKit
import Foundation

@main
struct UpdateFixtures {
    static func main() async throws {
        let base = URL(string: CommandLine.arguments[1])!
        let scratch = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let root = base.appendingPathComponent("releases")
        let installed = UpdateVersion("0.1.0-preview.2")!
        precondition(installed < UpdateVersion("v0.1.0-preview.10")!)
        precondition(UpdateVersion("0.1.0-preview.10")! < UpdateVersion("0.1.0")!)
        for invalid in ["v0.1", "0.01.0", "0.1.0-preview.0", "0.1.0-preview.+2", "0.1.0-preview.2-preview.3", "999999999999999999999.0.1"] {
            precondition(UpdateVersion(invalid) == nil)
        }
        let bytes = Data([0x50, 0x4B, 0x03, 0x04]) + Data(repeating: 0x2A, count: 65_535)
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let tag = "v0.1.0-preview.10"
        let name = "Scrollable-macOS-universal.zip"
        let assetURL = root.appendingPathComponent("download/\(tag)/\(name)")
        let asset: [String: Any] = [
            "name": name, "size": bytes.count, "digest": "sha256:\(hash)", "browser_download_url": assetURL.absoluteString
        ]
        func feed(_ asset: [String: Any]) throws -> Data {
            let records: [[String: Any]] = [
                ["tag_name": "v100.0.0", "draft": true, "assets": []],
                ["tag_name": "v0.1.0-preview.9", "draft": false, "assets": []],
                ["tag_name": tag, "draft": false, "assets": [asset], "name": "Scrollable Preview 10",
                 "published_at": "2026-12-06T18:30:00Z", "body": "Fixed a capture issue.\n"]
            ]
            return try JSONSerialization.data(withJSONObject: records)
        }
        func parse(_ asset: [String: Any], installed version: UpdateVersion = installed) throws -> UpdateRelease? {
            try UpdateRelease.newer(than: version, from: feed(asset), releaseRoot: root)
        }
        let release = try parse(asset)
        precondition(release?.version.description == "0.1.0-preview.10")
        precondition(release?.artifact?.digest == hash && release?.artifact?.size == bytes.count)
        let equal = try parse(asset, installed: UpdateVersion(tag)!)
        precondition(equal == nil)
        let notes = try UpdateRelease.latest(from: feed(asset), releaseRoot: root)
        precondition(notes?.version == UpdateVersion(tag))
        precondition(notes?.title == "Scrollable Preview 10" && notes?.body == "Fixed a capture issue.\n")
        precondition(notes?.publishedAt == ISO8601DateFormatter().date(from: "2026-12-06T18:30:00Z"))
        precondition(notes?.notes == root.appendingPathComponent("tag/\(tag)"))
        let badFields: [(String, Any)] = [
            ("digest", NSNull()), ("digest", "SHA256:\(hash)"), ("digest", "sha256:\(hash.uppercased())"),
            ("digest", "sha256:" + String(repeating: "g", count: 64)), ("digest", "sha256:\(hash.dropLast())"),
            ("name", "../\(name)"), ("size", 0), ("size", UpdateClient.artifactLimit + 1),
            ("browser_download_url", "https://example.invalid/\(name)")
        ]
        for (key, value) in badFields {
            var invalid = asset
            invalid[key] = value
            let parsed = try parse(invalid)
            precondition(parsed?.artifact == nil && parsed?.version == release?.version)
        }

        let client = UpdateClient(downloadRedirect: { $0.host == base.host && $0.port == base.port })
        func artifact(_ path: String) -> UpdateRelease.Artifact {
            .init(url: base.appendingPathComponent(path), filename: name, size: bytes.count, digest: hash)
        }
        let archive = scratch.appendingPathComponent("verified.zip")
        try await client.download(artifact("redirect"), to: archive)
        let verified = try Data(contentsOf: archive)
        precondition(verified == bytes)
        do {
            try await client.download(artifact("ok"), to: archive)
            preconditionFailure("Existing file must be preserved")
        } catch is CocoaError {
            let after = try Data(contentsOf: archive)
            precondition(after == verified)
        }
        let failures: [(String, (UpdateFailure) -> Bool)] = [
            ("wrong-hash", { if case .digest = $0 { return true }; return false }),
            ("short", { if case .length = $0 { return true }; return false }),
            ("long", { if case .length = $0 { return true }; return false }),
            ("bad-zip", { if case .zip = $0 { return true }; return false }),
            ("denied", { if case .redirect = $0 { return true }; return false }),
            ("missing", { if case .http(404) = $0 { return true }; return false })
        ]
        for (path, matches) in failures {
            let target = scratch.appendingPathComponent(path + ".zip")
            do {
                try await client.download(artifact(path), to: target)
                preconditionFailure("Unexpected success for \(path)")
            } catch let error as UpdateFailure {
                precondition(matches(error) && !FileManager.default.fileExists(atPath: target.path))
            }
        }
        print("Update fixtures passed: release parsing, redirect rules, ZIP and digest checks, and staged file writes.")
    }
}
