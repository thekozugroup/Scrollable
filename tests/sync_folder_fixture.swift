// Run in a disposable app bundle. Use the same scratch root and isolated
// preferences for each phase: configure, replace, retry, reselect.
import Foundation

@main
struct SyncFolderFixture {
    @MainActor static func main() async throws {
        guard CommandLine.arguments.count == 3,
              let vaultPath = ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] else {
            throw LibraryFailure("Usage: SyncFolderFixture DISPOSABLE_ROOT configure|replace|retry|reselect")
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let shared = root.appendingPathComponent("shared")
        let parked = root.appendingPathComponent("parked")
        let peer = root.appendingPathComponent("peer")
        let idFile = root.appendingPathComponent("capture-id")
        let key = "syncFoldersByVault"
        let files = FileManager.default
        let model = LibraryModel()
        precondition(model.vault.path == vaultPath && vaultPath.hasPrefix(root.path + "/"))
        let coordinator = SyncCoordinator.shared(for: model)

        switch CommandLine.arguments[2] {
        case "guarded-race":
            try files.createDirectory(at: shared, withIntermediateDirectories: true)
            let tested = SyncCoordinator(model: model) { vault, folder, identity in
                try files.moveItem(at: folder, to: parked)
                try files.createDirectory(at: folder, withIntermediateDirectories: false)
                return try await VaultRPC.call("sync_guarded", ["path": folder.path, "identity": identity], vault: vault)
            }
            try tested.selectFolder(shared)
            var settings = UserDefaults.standard.dictionary(forKey: key) as! [String: [String: Any]]
            settings[model.vault.standardizedFileURL.path]!["enabled"] = true
            UserDefaults.standard.set(settings, forKey: key)
            tested.loadSettings()
            await tested.syncNow()
            precondition(tested.status.contains("Sync failed"), tested.status)
            precondition(tryEmpty(shared))
        case "stale":
            try files.createDirectory(at: shared, withIntermediateDirectories: true)
            let gate = SyncFixtureGate()
            let tested = SyncCoordinator(model: model) { _, _, _ in try await gate.wait() }
            try tested.selectFolder(shared)
            tested.setEnabled(true)
            while !tested.working || !gate.waiting { await Task.yield() }
            tested.setEnabled(false)
            precondition(!tested.enabled && tested.folder == shared)
            tested.setEnabled(true)
            precondition(tested.enabled && tested.folder == shared)
            precondition(tested.status == "Ready to sync.")
            gate.finish()
            while tested.working { await Task.yield() }
            precondition(tested.status == "Ready to sync.")
            tested.setEnabled(false)
            precondition(tested.status == "Sync is off.")
        case "configure":
            try files.createDirectory(at: shared, withIntermediateDirectories: false)
            let note = try await rpc("save", ["title": "Synthetic base"], model.vault)
            let id = note["id"] as! String
            try id.write(to: idFile, atomically: true, encoding: .utf8)
            UserDefaults.standard.set(
                [model.vault.standardizedFileURL.path: ["enabled": true, "folder": shared.path]],
                forKey: key
            )
            coordinator.loadSettings()
            await coordinator.syncNow()
            precondition(coordinator.status.contains("Choose the sync folder again"))
            precondition(tryEmpty(shared))
            try coordinator.selectFolder(shared)
            await coordinator.syncNow()
            precondition(coordinator.status.contains("published: 1"))
            let result = try await rpc("sync", ["path": shared.path], peer)
            precondition(result["applied"] as? Int == 1)
        case "replace":
            let id = try String(contentsOf: idFile, encoding: .utf8)
            precondition(coordinator.status == "Ready to sync.")
            await coordinator.syncNow()
            precondition(coordinator.status.contains("published: 0"))
            _ = try await rpc("update", ["id": id, "title": "Local offline edit"], model.vault)
            _ = try await rpc("update", ["id": id, "title": "Peer offline edit"], peer)
            _ = try await rpc("sync", ["path": shared.path], peer)
            _ = try await rpc("save", ["title": "Unpublished local note"], model.vault)
            try files.moveItem(at: shared, to: parked)
            await coordinator.syncNow()
            precondition(coordinator.status.contains("unavailable"))
            try files.createDirectory(at: shared, withIntermediateDirectories: false)
            await coordinator.syncNow()
            precondition(coordinator.status.contains("folder has changed"))
            precondition(tryEmpty(shared))
        case "retry":
            await coordinator.syncNow()
            precondition(coordinator.status.contains("folder has changed"))
            precondition(tryEmpty(shared))
            try files.removeItem(at: shared)
            try files.moveItem(at: parked, to: shared)
            await coordinator.syncNow()
            precondition(coordinator.status.contains("conflicts: 1"))
            await coordinator.syncNow()
            precondition(coordinator.status.contains("conflicts: 0"))
        case "reselect":
            try files.moveItem(at: shared, to: parked)
            try files.createDirectory(at: shared, withIntermediateDirectories: false)
            await coordinator.syncNow()
            precondition(coordinator.status.contains("folder has changed"))
            _ = try await rpc("save", ["title": "Explicitly authorized note"], model.vault)
            try coordinator.selectFolder(shared)
            await coordinator.syncNow()
            precondition(coordinator.status.contains("published: 1"))
        default:
            throw LibraryFailure("Unknown fixture phase")
        }
        print("Sync folder phase passed: \(CommandLine.arguments[2])")
    }

    private static func tryEmpty(_ url: URL) -> Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path)) == []
    }

    private static func rpc(_ operation: String, _ fields: [String: Any], _ vault: URL) async throws -> [String: Any] {
        let data = try await VaultRPC.call(operation, fields, vault: vault)
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }
}

@MainActor
private final class SyncFixtureGate {
    private var continuation: CheckedContinuation<Data, Error>?
    var waiting: Bool { continuation != nil }
    func wait() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func finish() { continuation?.resume(returning: Data("{\"published\":99}".utf8)); continuation = nil }
}
