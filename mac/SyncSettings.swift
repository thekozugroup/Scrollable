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

    private static func identity(of folder: URL) throws -> (String, [String: Int64]) {
        // Read a fresh URL so Foundation does not reuse cached volume properties.
        let url = URL(fileURLWithPath: folder.path, isDirectory: true)
        var info = stat()
        guard stat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              let volume = try url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString else {
            throw LibraryFailure("The sync folder is unavailable or its identity could not be verified.")
        }
        let birth = info.st_birthtimespec
        return ("\(volume):\(info.st_ino):\(birth.tv_sec):\(birth.tv_nsec)",
                ["device": Int64(info.st_dev), "inode": Int64(info.st_ino), "birth_sec": Int64(birth.tv_sec), "birth_nsec": Int64(birth.tv_nsec)])
    }

    private func checkFolder(_ folder: URL) throws -> [String: Int64] {
        guard let folderIdentity else {
            throw LibraryFailure("Choose the sync folder again to confirm where this library can sync.")
        }
        let (current, values) = try Self.identity(of: folder)
        guard current == folderIdentity else {
            throw LibraryFailure("The sync folder has changed. Choose it again to confirm where this library can sync.")
        }
        return values
    }

    private func updateStatus() {
        guard enabled, let folder else { status = "Sync is off."; return }
        do {
            _ = try checkFolder(folder)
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
        let identity = try Self.identity(of: selected).0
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
        let identity: [String: Int64]
        do {
            identity = try checkFolder(folder)
        } catch {
            status = error.localizedDescription
            return
        }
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
            status = counts.isEmpty ? "Local exchange completed." : "Local exchange completed. " + counts.joined(separator: ", ")
            model.refresh()
        } catch {
            if model.vault == vault, configuredVault == vault, enabled, settingsGeneration == generation { status = "Sync failed: \(error.localizedDescription)" }
        }
    }
}

struct SyncSettings: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var coordinator: SyncCoordinator
    @State private var showsStatus = false

    init(model: LibraryModel) {
        self.model = model
        coordinator = SyncCoordinator.shared(for: model)
    }

    var body: some View {
        SettingsPage {
            SettingsPanel(title: "Library sync", icon: "arrow.triangle.2.circlepath", detail: "") {
                appearanceChoices("Mode", choices: [
                    (false, "This Mac", "desktopcomputer"), (true, "iCloud", "icloud")
                ], selection: Binding(get: { coordinator.enabled }, set: { enabled in
                    if enabled != coordinator.enabled { coordinator.setEnabled(enabled) }
                }))
                .padding(.vertical, 8)
                Divider()
                HStack(spacing: 8) {
                    Text("Status").fixedSize()
                    Spacer(minLength: 4)
                    if coordinator.working { ProgressView().controlSize(.small) }
                    Text(status)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Button("Sync status", systemImage: "info.circle") { showsStatus.toggle() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Sync status")
                        .popover(isPresented: $showsStatus) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Sync status").font(.headline)
                                Text(status).textSelection(.enabled)
                                Text("Choose a shared folder in iCloud Drive to exchange changes between Macs.")
                                    .foregroundStyle(.secondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(16)
                            .frame(width: 310, alignment: .leading)
                        }
                }
                .padding(.vertical, 8).frame(minHeight: 40)
            }
            if coordinator.enabled || coordinator.folder != nil {
                SettingsPanel(title: "Shared folder", icon: "folder", detail: "") {
                    HStack(spacing: 8) {
                        Text(coordinator.folder?.path ?? "No folder selected")
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Spacer(minLength: 4)
                        Button("Choose Folder…", action: coordinator.chooseFolder)
                            .fixedSize().disabled(coordinator.working)
                    }
                    .padding(.vertical, 8).frame(minHeight: 40)
                    Divider()
                    Button("Sync Now") { Task { await coordinator.syncNow() } }
                        .disabled(!coordinator.enabled || coordinator.working)
                        .frame(minHeight: 40)
                }
            }
        }
        .onChange(of: model.vault) { _, _ in coordinator.loadSettings() }
    }

    private var status: String {
        coordinator.enabled || coordinator.status != "Sync is off." ? coordinator.status : "Sync is off for this device"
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
