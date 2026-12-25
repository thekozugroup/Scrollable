import AppKit
import SwiftUI

struct BackupSchedule {
    static func isDue(enabled: Bool, destination: URL?, lastSuccess: Date?, interval: TimeInterval, now: Date, inFlight: Bool) -> Bool {
        enabled && destination != nil && interval > 0 && !inFlight && (lastSuccess.map { now.timeIntervalSince($0) >= interval } ?? true)
    }

    static func validateDestination(_ destination: URL, vault: URL) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw LibraryFailure("The backup destination is not an existing folder.")
        }
        let folder = destination.resolvingSymlinksInPath().standardizedFileURL.path
        let source = vault.resolvingSymlinksInPath().standardizedFileURL.path
        guard folder != source, !folder.hasPrefix(source + "/") else {
            throw LibraryFailure("Choose a folder outside the library.")
        }
    }
}

@MainActor
final class BackupCoordinator: ObservableObject {
    private static var instances: [ObjectIdentifier: BackupCoordinator] = [:]
    static func shared(for model: LibraryModel) -> BackupCoordinator {
        let key = ObjectIdentifier(model)
        if let existing = instances[key] { return existing }
        let instance = BackupCoordinator(model: model)
        instances[key] = instance
        return instance
    }

    private let model: LibraryModel
    private let key = "automaticBackupsByVault"
    private var vault: URL
    @Published private(set) var enabled = false
    @Published private(set) var destination: URL?
    @Published private(set) var interval: TimeInterval = 86400
    @Published private(set) var lastSuccess: Date?
    @Published private(set) var lastManualBackup: Date?
    @Published private(set) var working = false
    @Published private(set) var status = "Automatic backups are off."

    var lastBackup: Date? { [lastSuccess, lastManualBackup].compactMap { $0 }.max() }

    private init(model: LibraryModel) {
        self.model = model
        vault = model.vault
        load()
    }

    func load() {
        vault = model.vault
        let settings = (UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Any]])?[vault.standardizedFileURL.path] ?? [:]
        destination = (settings["destination"] as? String).flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        enabled = (settings["enabled"] as? Bool ?? false) && destination != nil
        interval = (settings["interval"] as? Double).flatMap { $0 > 0 ? $0 : nil } ?? 86400
        lastSuccess = settings["lastSuccess"] as? Date
        lastManualBackup = settings["lastManualBackup"] as? Date
        status = enabled ? "Automatic backups are on while the app is open." : "Automatic backups are off."
    }

    private func save(for target: URL? = nil, last: Date? = nil) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Any]] ?? [:]
        let path = (target ?? vault).standardizedFileURL.path
        if let last {
            var entry = all[path] ?? [:]
            entry["lastSuccess"] = last
            all[path] = entry
        } else {
            var entry = all[path] ?? [:]
            entry["enabled"] = enabled
            entry["interval"] = interval
            entry["destination"] = destination?.path ?? ""
            entry["lastSuccess"] = lastSuccess
            all[path] = entry
        }
        UserDefaults.standard.set(all, forKey: key)
    }

    func manualBackup() async throws -> URL? {
        guard !working else { return nil }
        let target = model.vault
        let library = model.spaceDragLibrary
        working = true
        defer { working = false }
        let panel = NSSavePanel()
        panel.title = "Back Up Library"
        panel.message = "Choose a new folder for the backup."
        panel.nameFieldStringValue = "Palette Backup"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return nil }
        guard model.vault == target, model.spaceDragLibrary == library else {
            throw LibraryFailure("The active library changed. Open the backup panel again.")
        }
        _ = try await VaultRPC.call("backup", ["path": destination.path], vault: target)
        let completed = Date()
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Any]] ?? [:]
        all[target.standardizedFileURL.path, default: [:]]["lastManualBackup"] = completed
        UserDefaults.standard.set(all, forKey: key)
        if vault == target { lastManualBackup = completed }
        return destination
    }

    func backUpNow() async {
        let target = model.vault
        let library = model.spaceDragLibrary
        do {
            if let destination = try await manualBackup(), model.vault == target, model.spaceDragLibrary == library {
                status = "Backup created at \(destination.path)."
            }
        } catch {
            if model.vault == target, model.spaceDragLibrary == library {
                status = "Backup failed: \(error.localizedDescription)"
            }
        }
    }

    func chooseDestination() {
        let panel = NSOpenPanel()
        panel.title = "Choose Automatic Backup Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            try BackupSchedule.validateDestination(folder, vault: vault)
            destination = folder
            save()
            status = "Backup folder selected."
        } catch { status = error.localizedDescription }
    }

    func setEnabled(_ value: Bool) {
        if value && destination == nil { chooseDestination() }
        guard !value || destination != nil else { return }
        enabled = value
        save()
        status = value ? "Automatic backups are on while the app is open." : "Automatic backups are off."
        if value { Task { await runIfDue() } }
    }

    func setInterval(_ value: TimeInterval) {
        guard value > 0 else { return }
        interval = value
        save()
        Task { await runIfDue() }
    }

    func runIfDue(now: Date = Date()) async {
        guard vault == model.vault, BackupSchedule.isDue(enabled: enabled, destination: destination, lastSuccess: lastSuccess, interval: interval, now: now, inFlight: working), let folder = destination else { return }
        let target = vault
        working = true
        status = "Creating automatic backup…"
        defer { working = false }
        do {
            try BackupSchedule.validateDestination(folder, vault: target)
            let name = "Scrollable Backup \(UUID().uuidString)"
            let path = folder.appendingPathComponent(name, isDirectory: true)
            _ = try await VaultRPC.call("backup", ["path": path.path], vault: target)
            let completed = Date()
            save(for: target, last: completed)
            if vault == target {
                lastSuccess = completed
                status = "Automatic backup created: \(path.path)"
            }
        } catch {
            if vault == target { status = "Automatic backup failed: \(error.localizedDescription)" }
        }
    }

    func openBackup() {
        let panel = NSOpenPanel()
        panel.title = "Open Existing Backup"
        panel.message = "Select a backup folder to open as a separate library."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        guard panel.runModal() == .OK, let selected = panel.url else { return }
        let database = selected.appendingPathComponent("scrollable.sqlite3")
        let files = selected.appendingPathComponent("files", isDirectory: true)
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: database.path), FileManager.default.fileExists(atPath: files.path, isDirectory: &directory), directory.boolValue else {
            status = "This folder does not contain a Palette backup."
            return
        }
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = ["-readonly", database.path, "PRAGMA quick_check; SELECT count(*) FROM captures; SELECT count(*) FROM capture_spaces;"]
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, String(decoding: data, as: UTF8.self).hasPrefix("ok\n") else {
                status = "The backup database failed verification."
                return
            }
        } catch {
            status = "Could not verify backup: \(error.localizedDescription)"
            return
        }
        do {
            try model.switchVault(selected)
            load()
            status = "Opened backup as a separate library. The previous library was not overwritten."
        } catch { status = "Could not open backup: \(error.localizedDescription)" }
    }
}

struct BackupSettings: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var coordinator: BackupCoordinator

    init(model: LibraryModel) {
        self.model = model
        coordinator = BackupCoordinator.shared(for: model)
    }

    var body: some View {
        SettingsPage {
            SettingsPanel(title: "Backups", icon: "externaldrive", detail: "") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Library backup")
                        if let last = coordinator.lastBackup {
                            Text("Last backup \(last.formatted(.relative(presentation: .named)))")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("No backups yet").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("Back Up Now…") { Task { await coordinator.backUpNow() } }
                        .fixedSize().disabled(coordinator.working)
                }
                .padding(.vertical, 8).frame(minHeight: 40)
                Divider()
                SettingsSwitch(title: "Automatic backups",
                               isOn: Binding(get: { coordinator.enabled }, set: { coordinator.setEnabled($0) }))
                    .disabled(coordinator.working)
            }
            if coordinator.enabled {
                SettingsPanel(title: "Schedule", icon: "clock", detail: "") {
                    HStack(spacing: 8) {
                        Text(coordinator.destination?.path ?? "No backup folder selected")
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Spacer(minLength: 4)
                        Button("Choose Folder…") { coordinator.chooseDestination() }
                            .fixedSize()
                    }
                    .padding(.vertical, 8).frame(minHeight: 40)
                    Divider()
                    HStack {
                        Text("Interval").accessibilityHidden(true)
                        Spacer()
                        Picker("Interval", selection: Binding(get: { coordinator.interval }, set: { coordinator.setInterval($0) })) {
                            Text("Every hour").tag(TimeInterval(3600))
                            Text("Every day").tag(TimeInterval(86400))
                            Text("Every week").tag(TimeInterval(604800))
                        }
                        .labelsHidden().pickerStyle(.menu).fixedSize()
                    }
                    .frame(minHeight: 40)
                }
                .disabled(coordinator.working)
            }
            if coordinator.working || coordinator.status != "Automatic backups are off." {
                SettingsPanel(title: "Status", icon: "info.circle", detail: "") {
                    HStack(spacing: 8) {
                        if coordinator.working { ProgressView().controlSize(.small) }
                        Text(coordinator.status)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 8).frame(minHeight: 40)
                }
            }
            SettingsPanel(title: "Existing backups", icon: "folder", detail: "Opening a backup switches to a separate library.") {
                Button("Open Existing Backup…") { coordinator.openBackup() }
                    .disabled(coordinator.working)
                    .frame(minHeight: 40)
            }
        }
        .onChange(of: model.vault) { _, _ in coordinator.load() }
    }
}

private struct AutomaticBackup: ViewModifier {
    @ObservedObject var model: LibraryModel
    @ObservedObject var coordinator: BackupCoordinator

    func body(content: Content) -> some View {
        content.task(id: model.vault) {
            coordinator.load()
            while !Task.isCancelled {
                await coordinator.runIfDue()
                do { try await Task.sleep(nanoseconds: 60_000_000_000) }
                catch { break }
            }
        }
    }
}

extension View {
    func automaticBackup(model: LibraryModel) -> some View {
        modifier(AutomaticBackup(model: model, coordinator: BackupCoordinator.shared(for: model)))
    }
}
