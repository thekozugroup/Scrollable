import AppKit
import Darwin
import SwiftUI

@MainActor
final class SyncCoordinator: ObservableObject {
    private static var instances: [ObjectIdentifier: SyncCoordinator] = [:]
    static func shared(for model: LibraryModel) -> SyncCoordinator {
        let key = ObjectIdentifier(model)
        if let existing = instances[key] { return existing }
        let coordinator = SyncCoordinator(model: model)
        instances[key] = coordinator
        return coordinator
    }

    private let model: LibraryModel
    private let syncCall: (URL, URL, [String: Int64]) async throws -> Data
    private let preferencesKey = "syncFoldersByVault"
    @Published private(set) var enabled = false
    @Published private(set) var folder: URL?
    @Published private(set) var working = false
    @Published private(set) var status = "Sync is off."
    private var configuredVault: URL
    private var folderIdentity: String?
    private var settingsGeneration = 0

    private static func identity(of folder: URL) throws -> String {
        // Read a fresh URL so Foundation does not reuse cached volume properties.
        let url = URL(fileURLWithPath: folder.path, isDirectory: true)
        var info = stat()
        guard stat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              let volume = try url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString else {
            throw LibraryFailure("The sync folder is unavailable or its identity could not be verified.")
        }
        let birth = info.st_birthtimespec
        return "\(volume):\(info.st_ino):\(birth.tv_sec):\(birth.tv_nsec)"
    }

    private func checkFolder(_ folder: URL) throws {
        guard let folderIdentity else {
            throw LibraryFailure("Choose the sync folder again to confirm where this library can sync.")
        }
        guard try Self.identity(of: folder) == folderIdentity else {
            throw LibraryFailure("The sync folder has changed. Choose it again to confirm where this library can sync.")
        }
    }

    private func updateStatus() {
        guard enabled, let folder else { status = "Sync is off."; return }
        do {
            try checkFolder(folder)
            status = "Ready to sync."
        } catch {
            status = error.localizedDescription
        }
    }

    init(model: LibraryModel, syncCall: @escaping (URL, URL, [String: Int64]) async throws -> Data = { vault, folder, identity in
        try await VaultRPC.call("sync_guarded", ["path": folder.path, "identity": identity], vault: vault)
    }) {
        self.model = model
        self.syncCall = syncCall
        configuredVault = model.vault
        loadSettings()
    }

    func loadSettings() {
        settingsGeneration &+= 1
        configuredVault = model.vault
        let all = UserDefaults.standard.dictionary(forKey: preferencesKey) as? [String: [String: Any]] ?? [:]
        let settings = all[configuredVault.standardizedFileURL.path] ?? [:]
        folder = (settings["folder"] as? String).flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        enabled = (settings["enabled"] as? Bool ?? false) && folder != nil
        folderIdentity = settings["folderIdentity"] as? String
        updateStatus()
    }

    private func saveSettings() {
        var all = UserDefaults.standard.dictionary(forKey: preferencesKey) as? [String: [String: Any]] ?? [:]
        var settings: [String: Any] = ["enabled": enabled, "folder": folder?.path ?? ""]
        settings["folderIdentity"] = folderIdentity
        all[configuredVault.standardizedFileURL.path] = settings
        UserDefaults.standard.set(all, forKey: preferencesKey)
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Shared Sync Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let selected = panel.url else { return }
        do {
            try selectFolder(selected)
            if enabled { Task { await syncNow() } }
        } catch {
            status = error.localizedDescription
        }
    }

    func selectFolder(_ selected: URL) throws {
        guard !working, configuredVault == model.vault else {
            throw LibraryFailure("The sync settings changed. Choose the folder again.")
        }
        let identity = try Self.identity(of: selected)
        settingsGeneration &+= 1
        folder = selected
        folderIdentity = identity
        saveSettings()
        updateStatus()
    }

    func setEnabled(_ value: Bool) {
        if value && folder == nil { chooseFolder() }
        guard !value || folder != nil else { return }
        if enabled != value { settingsGeneration &+= 1 }
        enabled = value
        saveSettings()
        updateStatus()
        if value { Task { await syncNow() } }
    }

    func syncNow() async {
        guard enabled, let folder, !working, configuredVault == model.vault else { return }
        do {
            try checkFolder(folder)
        } catch {
            status = error.localizedDescription
            return
        }
        var info = stat()
        let fresh = URL(fileURLWithPath: folder.path, isDirectory: true)
        guard stat(folder.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              let volume = try? fresh.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString,
              "\(volume):\(info.st_ino):\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)" == folderIdentity else {
            status = "The sync folder has changed. Choose it again to confirm where this library can sync."
            return
        }
        let identity: [String: Int64] = ["device": Int64(info.st_dev), "inode": Int64(info.st_ino),
                                         "birth_sec": Int64(info.st_birthtimespec.tv_sec), "birth_nsec": Int64(info.st_birthtimespec.tv_nsec)]
        let vault = configuredVault
        let generation = settingsGeneration
        working = true
        status = "Syncing…"
        defer { working = false }
        do {
            let data = try await syncCall(vault, folder, identity)
            guard model.vault == vault, configuredVault == vault, enabled, settingsGeneration == generation else { return }
            guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw LibraryFailure("The sync service returned an invalid result.")
            }
            let counts = result.keys.sorted().compactMap { key -> String? in
                guard let value = result[key] as? NSNumber,
                      CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
                return "\(key.replacingOccurrences(of: "_", with: " ")): \(value)"
            }
            status = counts.isEmpty ? "Sync completed." : "Sync completed. " + counts.joined(separator: ", ")
            model.refresh()
        } catch {
            if model.vault == vault, configuredVault == vault, enabled, settingsGeneration == generation { status = "Sync failed: \(error.localizedDescription)" }
        }
    }
}

struct SyncSettings: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var coordinator: SyncCoordinator

    init(model: LibraryModel) {
        self.model = model
        coordinator = SyncCoordinator.shared(for: model)
    }

    var body: some View {
        Form {
            Section("Sync") {
                Toggle("Sync using a shared folder", isOn: Binding(
                    get: { coordinator.enabled }, set: { coordinator.setEnabled($0) }
                ))
                HStack {
                    Text(coordinator.folder?.path ?? "No folder selected")
                        .textSelection(.enabled)
                    Button("Choose Folder…") { coordinator.chooseFolder() }
                        .disabled(coordinator.working)
                }
                Button("Sync Now") { Task { await coordinator.syncNow() } }
                    .disabled(!coordinator.enabled || coordinator.working)
                if coordinator.working { ProgressView().controlSize(.small) }
                Text(coordinator.status).textSelection(.enabled)
                Text("Your library stays available on this Mac when the shared folder is offline.")
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .onChange(of: model.vault) { _, _ in coordinator.loadSettings() }
    }
}

private struct AutomaticSync: ViewModifier {
    @ObservedObject var model: LibraryModel
    @ObservedObject var coordinator: SyncCoordinator

    func body(content: Content) -> some View {
        content
            .task(id: model.vault) {
                coordinator.loadSettings()
                while !Task.isCancelled {
                    await coordinator.syncNow()
                    do { try await Task.sleep(nanoseconds: 60_000_000_000) }
                    catch { break }
                }
            }
    }
}

extension View {
    func automaticSync(model: LibraryModel) -> some View {
        modifier(AutomaticSync(model: model, coordinator: SyncCoordinator.shared(for: model)))
    }
}
