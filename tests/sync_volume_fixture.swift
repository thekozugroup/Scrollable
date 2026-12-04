import Foundation
@main struct SyncVolumeFixture {
    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let phase = CommandLine.arguments[2]
        let folder = root.appendingPathComponent("mount/shared")
        let model = LibraryModel()
        let sync = SyncCoordinator.shared(for: model)
        switch phase {
        case "configure":
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            _ = try await VaultRPC.call("save", ["title":"Volume synthetic"], vault:model.vault)
            try sync.selectFolder(folder)
            var settings = UserDefaults.standard.dictionary(forKey: "syncFoldersByVault") as! [String:[String:Any]]
            settings[model.vault.standardizedFileURL.path]!["enabled"] = true
            UserDefaults.standard.set(settings, forKey: "syncFoldersByVault")
            sync.loadSettings()
            await sync.syncNow()
            precondition(sync.status.contains("published: 1"), sync.status)
        case "remount":
            await sync.syncNow()
            precondition(sync.status.contains("published: 0"), sync.status)
        case "substitute":
            _ = try await VaultRPC.call("save", ["title":"Pending synthetic"], vault:model.vault)
            await sync.syncNow()
            precondition(sync.status.contains("folder has changed"), sync.status)
            let contents = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            precondition(contents.isEmpty)
            try sync.selectFolder(folder)
            await sync.syncNow()
            precondition(sync.status.contains("published:"), sync.status)
        default: fatalError("invalid phase")
        }
        print("\(phase): \(sync.status)")
    }
}
