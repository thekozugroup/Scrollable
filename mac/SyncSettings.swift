import AppKit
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
    private let preferencesKey = "syncFoldersByVault"
    @Published private(set) var enabled = false
    @Published private(set) var folder: URL?
    @Published private(set) var working = false
    @Published private(set) var status = "Sync is off."
    private var configuredVault: URL

    private init(model: LibraryModel) {
        self.model = model
        configuredVault = model.vault
        loadSettings()
    }

    func loadSettings() {
        configuredVault = model.vault
        let all = UserDefaults.standard.dictionary(forKey: preferencesKey) as? [String: [String: Any]] ?? [:]
        let settings = all[configuredVault.standardizedFileURL.path] ?? [:]
        folder = (settings["folder"] as? String).flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        enabled = (settings["enabled"] as? Bool ?? false) && folder != nil
        status = enabled ? "Ready to sync." : "Sync is off."
    }

    private func saveSettings() {
        var all = UserDefaults.standard.dictionary(forKey: preferencesKey) as? [String: [String: Any]] ?? [:]
        all[configuredVault.standardizedFileURL.path] = ["enabled": enabled, "folder": folder?.path ?? ""]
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
        folder = selected
        saveSettings()
        if enabled { Task { await syncNow() } }
    }

    func setEnabled(_ value: Bool) {
        if value && folder == nil { chooseFolder() }
        guard !value || folder != nil else { return }
        enabled = value
        saveSettings()
        status = value ? "Ready to sync." : "Sync is off."
        if value { Task { await syncNow() } }
    }

    func syncNow() async {
        guard enabled, let folder, !working, configuredVault == model.vault else { return }
        let vault = configuredVault
        working = true
        status = "Syncing…"
        defer { working = false }
        do {
            let data = try await VaultRPC.call("sync", ["path": folder.path], vault: vault)
            guard model.vault == vault, enabled else { return }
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
            if model.vault == vault, enabled { status = "Sync failed: \(error.localizedDescription)" }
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
