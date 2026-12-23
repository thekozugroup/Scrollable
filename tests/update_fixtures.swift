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
        let paletteName = "Palette-macOS-universal.zip"
        var palette = asset
        palette["name"] = paletteName
        palette["browser_download_url"] = root.appendingPathComponent("download/\(tag)/\(paletteName)").absoluteString
        let renamed = try parse(palette)
        precondition(renamed?.artifact?.filename == paletteName)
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
        try await installFixture(in: scratch)
        print("Update fixtures passed: release checks, signed ZIP staging, atomic replacement, and launch rollback.")
    }

    private static func installFixture(in scratch: URL) async throws {
        let manager = FileManager.default
        let root = scratch.resolvingSymlinksInPath().appendingPathComponent("install-fixture")
        let app = root.appendingPathComponent("Installed Scrollable.app", isDirectory: true)
        let source = root.appendingPathComponent("source/Palette.app", isDirectory: true)
        let old = UpdateVersion("0.1.0-preview.2")!
        let new = UpdateVersion("0.1.0")!

        func run(_ command: String, _ arguments: [String]) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command)
            process.arguments = arguments
            try process.run()
            process.waitUntilExit()
            precondition(process.terminationStatus == 0)
        }

        func makeApp(at url: URL, build: String, tag: String? = nil) throws {
            let directory = url.appendingPathComponent("Contents/MacOS")
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            let resources = url.appendingPathComponent("Contents/Resources")
            try manager.createDirectory(at: resources, withIntermediateDirectories: true)
            try Data("Original".utf8).write(to: resources.appendingPathComponent("fixture.txt"))
            try manager.copyItem(at: Bundle.main.executableURL!,
                                 to: directory.appendingPathComponent("Scrollable"))
            var info = ["CFBundleIdentifier": UpdateInstaller.identifier, "CFBundlePackageType": "APPL",
                        "CFBundleExecutable": "Scrollable", "CFBundleShortVersionString": "0.1.0",
                        "CFBundleVersion": build]
            info["ScrollableReleaseTag"] = tag
            let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try plist.write(to: url.appendingPathComponent("Contents/Info.plist"))
            try run("/usr/bin/codesign", ["--force", "--sign", "-", url.path])
        }

        try makeApp(at: app, build: "2")
        try makeApp(at: source, build: "10", tag: "v0.1.0")
        precondition(UpdateVersion.installed(in: Bundle(url: app)!) == old)
        precondition(UpdateVersion.installed(in: Bundle(url: source)!) == new)
        let stage = try UpdateInstaller.staging(for: app)
        defer { try? manager.removeItem(at: stage) }
        let archive = stage.appendingPathComponent("Verified.zip")
        let candidate = stage.appendingPathComponent("Palette.app", isDirectory: true)
        try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", source.path, archive.path])
        do {
            try UpdateInstaller.prepare(archive, in: stage, current: app, version: old)
            preconditionFailure("The signed release must match the expected version")
        } catch UpdateInstallFailure.bundle {}
        try manager.removeItem(at: candidate)
        try UpdateInstaller.prepare(archive, in: stage, current: app, version: new)
        let plist = "Contents/Info.plist"
        let oldData = try Data(contentsOf: app.appendingPathComponent(plist))
        let newData = try Data(contentsOf: candidate.appendingPathComponent(plist))
        do {
            try await UpdateInstaller.replace(app, with: candidate) {
                let installed = try Data(contentsOf: app.appendingPathComponent(plist))
                precondition(installed == newData)
                throw CocoaError(.fileReadUnknown)
            }
            preconditionFailure("A launch failure must roll back")
        } catch UpdateInstallFailure.launch {}
        let restored = try Data(contentsOf: app.appendingPathComponent(plist))
        precondition(restored == oldData)
        try Data("Tampered".utf8).write(to: candidate.appendingPathComponent("Contents/Resources/fixture.txt"))
        do {
            try UpdateInstaller.validate(candidate, replacing: app, version: new)
            preconditionFailure("A modified resource must fail signature validation")
        } catch UpdateInstallFailure.signature {}
    }
}
