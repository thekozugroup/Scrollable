import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct CSVPreview: Decodable {
    struct Spaces: Decodable {
        let valid: Int
        let skipped: Int
        let invalid: Int
    }
    let valid: Int
    let valid_rows: Int?
    let invalid: Int
    let skipped: Int
    let problems: [String]
    let hosted_assets: [HostedCSVAsset]?
    let spaces: Spaces?
}

private struct CSVImportResult: Decodable {
    struct Spaces: Decodable {
        let imported: Int
        let skipped: Int
        let invalid: Int
    }
    let imported: Int
    let skipped: Int
    let invalid: Int
    let problems: [String]?
    let spaces: Spaces?
}

private struct CSVExportResult: Decodable {
    let exported: Int
}

private final class DataSettingsStatus: ObservableObject {
    @Published var working = false
    @Published var message: String?
    @Published var preview: CSVPreview?
    var source: URL?
    var isResurf = false
    var previewVault: URL?
}

struct DataSettings: View {
    @ObservedObject var model: LibraryModel
    @StateObject private var status = DataSettingsStatus()
    @State private var confirmingResurf = false
    @State private var duplicates = "skip"
    @State private var preserveIDs = true
    @State private var createSpaces = true
    @State private var downloadHosted = false

    private func transferFields(_ url: URL, isResurf: Bool) -> [String: Any] {
        if isResurf { return ["path": url.path] }
        return ["path": url.path, "duplicates": duplicates, "preserve_ids": preserveIDs,
                "create_spaces": createSpaces, "download_hosted": downloadHosted]
    }

    private func refreshCSVPreview() {
        if !status.working, !status.isResurf, let url = status.source { previewTransfer(url, isResurf: false) }
    }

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
                Group {
                    Picker("Duplicates", selection: $duplicates) {
                        Text("Skip").tag("skip")
                        Text("Update").tag("update")
                        Text("Copy").tag("copy")
                    }
                    .disabled(!preserveIDs)
                    Toggle("Create missing spaces", isOn: $createSpaces)
                    Toggle("Preserve capture IDs", isOn: $preserveIDs)
                    Toggle("Download hosted notes and files", isOn: $downloadHosted)
                }
                .disabled(status.working)
                .onChange(of: duplicates) { _, _ in refreshCSVPreview() }
                .onChange(of: createSpaces) { _, _ in refreshCSVPreview() }
                .onChange(of: preserveIDs) { _, _ in refreshCSVPreview() }
                .onChange(of: downloadHosted) { _, _ in refreshCSVPreview() }
                if !status.isResurf, let preview = status.preview {
                    Text("\(preview.valid_rows ?? preview.valid) valid · \(preview.invalid) invalid · \(preview.skipped) skipped")
                    ForEach(Array(preview.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem).textSelection(.enabled)
                    }
                    if let assets = preview.hosted_assets, !assets.isEmpty {
                        let origins = Set(assets.compactMap(\.origin)).sorted()
                        LabeledContent("Download origins", value: origins.joined(separator: ", "))
                    }
                    Button(preview.hosted_assets?.isEmpty == false ? "Download and Import" : "Import Valid Rows") {
                        importTransfer()
                    }
                        .disabled(status.working || (preview.valid_rows ?? preview.valid) == 0 || status.previewVault != model.vault)
                }
            }
            Section("Resurf 2.x vault") {
                Text("Choose an unzipped Resurf vault folder to preview the captures and Spaces to import.")
                Button("Choose Resurf Vault…") { chooseResurf() }
                    .disabled(status.working)
                if status.isResurf, let preview = status.preview {
                    Text("Captures: \(preview.valid) valid · \(preview.invalid) invalid · \(preview.skipped) skipped")
                    if let spaces = preview.spaces {
                        Text("Spaces: \(spaces.valid) new · \(spaces.invalid) invalid · \(spaces.skipped) skipped")
                    }
                    ForEach(Array(preview.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem).textSelection(.enabled)
                    }
                    Button("Import Resurf Vault…") { confirmingResurf = true }
                        .disabled(status.working || (preview.valid == 0 && (preview.spaces?.valid ?? 0) == 0)
                                  || status.previewVault != model.vault)
                }
            }
            if status.working { ProgressView().controlSize(.small) }
            if let message = status.message { Text(message).textSelection(.enabled) }
        }
        .padding()
        .confirmationDialog("Import Resurf Vault?", isPresented: $confirmingResurf) {
            Button("Import") { importTransfer() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Copy \(status.preview?.valid ?? 0) captures and create \(status.preview?.spaces?.valid ?? 0) Spaces. The original vault stays read-only.")
        }
        .onChange(of: model.vault) { _, _ in
            status.preview = nil
            status.source = nil
            status.previewVault = nil
        }
    }

    private func chooseCSV() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        previewTransfer(url, isResurf: false)
    }

    private func chooseResurf() {
        let panel = NSOpenPanel()
        panel.title = "Choose Unzipped Resurf Vault"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        previewTransfer(url, isResurf: true)
    }

    private func previewTransfer(_ url: URL, isResurf: Bool) {
        let vault = model.vault
        status.isResurf = isResurf
        status.preview = nil
        status.source = nil
        status.previewVault = nil
        status.message = nil
        status.working = true
        let fields = transferFields(url, isResurf: isResurf)
        Task {
            defer { status.working = false }
            do {
                let data = try await VaultRPC.call(isResurf ? "resurf_preview" : "csv_preview", fields, vault: vault)
                let preview = try JSONDecoder().decode(CSVPreview.self, from: data)
                guard model.vault == vault else { return }
                status.preview = preview
                status.source = url
                status.previewVault = vault
                status.message = "Preview: \(url.lastPathComponent)"
            } catch {
                status.message = "Preview failed: \(error.localizedDescription)"
            }
        }
    }

    private func importTransfer() {
        guard let url = status.source, let vault = status.previewVault, vault == model.vault else { return }
        let assets = status.preview?.hosted_assets ?? []
        let operation = status.isResurf ? "resurf_import" : "csv_import"
        let library = model.spaceDragLibrary
        let importFields = transferFields(url, isResurf: status.isResurf)
        status.working = true
        status.message = nil
        Task {
            var staging: URL?
            defer {
                if let staging { try? FileManager.default.removeItem(at: staging) }
                status.working = false
            }
            do {
                var fields = importFields
                if !assets.isEmpty {
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Scrollable-CSV-\(UUID())",
                                                                                                isDirectory: true)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                            attributes: [.posixPermissions: 0o700])
                    staging = folder
                    fields["hosted_files"] = try await HostedCSV.fetch(assets, into: folder)
                }
                guard vault == model.vault && library == model.spaceDragLibrary else { return }
                let data = try await VaultRPC.call(operation, fields, vault: vault)
                let result = try JSONDecoder().decode(CSVImportResult.self, from: data)
                status.preview = nil
                status.source = nil
                status.previewVault = nil
                var messages = ["Imported \(result.imported) captures. Skipped \(result.skipped). Invalid \(result.invalid)."]
                if let spaces = result.spaces {
                    messages.append("Imported \(spaces.imported) Spaces. Skipped \(spaces.skipped). Invalid \(spaces.invalid).")
                }
                status.message = (messages + (result.problems ?? [])).joined(separator: "\n")
                if model.vault == vault { model.refresh() }
            } catch {
                status.message = "Import failed: \(error.localizedDescription). Preview the source again before retrying."
                status.preview = nil
                status.source = nil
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
        status.working = true
        Task {
            defer { status.working = false }
            do {
                if let destination = try await BackupCoordinator.shared(for: model).manualBackup() {
                    status.message = "Backup created at \(destination.path)."
                }
            } catch {
                status.message = "Backup failed: \(error.localizedDescription)"
            }
        }
    }
}
