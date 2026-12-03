import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct CSVPreview: Decodable {
    let valid: Int
    let invalid: Int
    let skipped: Int
    let problems: [String]
}

private struct CSVImportResult: Decodable {
    let imported: Int
    let skipped: Int
    let invalid: Int
}

private struct CSVExportResult: Decodable {
    let exported: Int
}

private final class DataSettingsStatus: ObservableObject {
    @Published var working = false
    @Published var message: String?
    @Published var preview: CSVPreview?
    var csv: URL?
    var previewVault: URL?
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
                Text("Preview a CSV before importing, or export captures and their files to a new folder.")
                HStack {
                    Button("Choose CSV…") { chooseCSV() }
                    Button("Export CSV…") { exportCSV() }
                }
                .disabled(status.working)
                if let preview = status.preview {
                    Text("\(preview.valid) valid · \(preview.invalid) invalid · \(preview.skipped) skipped")
                    ForEach(Array(preview.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem).textSelection(.enabled)
                    }
                    Button("Import Valid Rows") { importCSV() }
                        .disabled(status.working || preview.valid == 0 || status.previewVault != model.vault)
                }
            }
            if status.working { ProgressView().controlSize(.small) }
            if let message = status.message { Text(message).textSelection(.enabled) }
        }
        .padding()
        .onChange(of: model.vault) { _, _ in
            status.preview = nil
            status.csv = nil
            status.previewVault = nil
        }
    }

    private func chooseCSV() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let vault = model.vault
        status.preview = nil
        status.csv = nil
        status.previewVault = nil
        status.message = nil
        status.working = true
        Task {
            defer { status.working = false }
            do {
                let data = try await VaultRPC.call("csv_preview", ["path": url.path], vault: vault)
                let preview = try JSONDecoder().decode(CSVPreview.self, from: data)
                guard model.vault == vault else { return }
                status.preview = preview
                status.csv = url
                status.previewVault = vault
                status.message = "Preview: \(url.lastPathComponent)"
            } catch {
                status.message = "Preview failed: \(error.localizedDescription)"
            }
        }
    }

    private func importCSV() {
        guard let url = status.csv, let vault = status.previewVault, vault == model.vault else { return }
        status.working = true
        status.message = nil
        Task {
            defer { status.working = false }
            do {
                let data = try await VaultRPC.call("csv_import", ["path": url.path], vault: vault)
                let result = try JSONDecoder().decode(CSVImportResult.self, from: data)
                status.preview = nil
                status.csv = nil
                status.previewVault = nil
                status.message = "Imported \(result.imported); skipped \(result.skipped); invalid \(result.invalid)."
                if model.vault == vault { model.refresh() }
            } catch {
                status.message = "Import failed: \(error.localizedDescription). Preview the CSV again before retrying."
                status.preview = nil
                status.csv = nil
                status.previewVault = nil
            }
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.title = "Export CSV"
        panel.message = "Choose a new folder for the export."
        panel.nameFieldStringValue = "Scrollable Export"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let vault = model.vault
        status.working = true
        status.message = nil
        Task {
            defer { status.working = false }
            do {
                let data = try await VaultRPC.call("csv_export", ["path": destination.path], vault: vault)
                let result = try JSONDecoder().decode(CSVExportResult.self, from: data)
                status.message = "Exported \(result.exported) captures to \(destination.path)."
            } catch {
                status.message = "Export failed: \(error.localizedDescription)"
            }
        }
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
