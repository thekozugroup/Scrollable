import AppKit
import SwiftUI
import UniformTypeIdentifiers

private final class DataSettingsStatus: ObservableObject {
    @Published var working = false
    @Published var message: String?
}

struct DataSettings: View {
    @ObservedObject var model: LibraryModel
    @StateObject private var status = DataSettingsStatus()

    var body: some View {
        Form {
            Section("Backup") {
                Text("Create a restorable copy of the library and its attachments.")
                Button("Back Up Library…") { backup() }
                    .disabled(status.working)
            }
            Section("CSV transfer") {
                Text("CSV import and export are not yet available.")
            }
            if let message = status.message { Text(message).textSelection(.enabled) }
        }
        .padding()
    }

    private func backup() {
        let panel = NSSavePanel()
        panel.title = "Back Up Library"
        panel.message = "Choose a new folder for the backup."
        panel.nameFieldStringValue = "Scrollable Backup"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let vault = model.vault
        status.working = true
        status.message = nil
        Task {
            defer { status.working = false }
            do {
                _ = try await VaultRPC.call("backup", ["path": destination.path], vault: vault)
                status.message = "Backup created at \(destination.path)."
            } catch {
                status.message = "Backup failed: \(error.localizedDescription)"
            }
        }
    }
}
