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
    var isArchive = false
    var previewVault: URL?
    var previewLibrary: UUID?
    var reviewedCSVOptions: [String: String]?
}

struct DataSettings: View {
    @ObservedObject var model: LibraryModel
    @StateObject private var status = DataSettingsStatus()
    @State private var confirmingArchive = false
    @State private var duplicates = "skip"
    @State private var preserveIDs = true
    @State private var createSpaces = true
    @State private var downloadHosted = false

    private var csvOptions: [String: String] {
        ["duplicates": duplicates, "preserve_ids": String(preserveIDs),
         "create_spaces": String(createSpaces), "download_hosted": String(downloadHosted)]
    }

    private func transferFields(_ url: URL, isArchive: Bool) -> [String: Any] {
        if isArchive { return ["path": url.path] }
        return ["path": url.path, "duplicates": duplicates, "preserve_ids": preserveIDs,
                "create_spaces": createSpaces, "download_hosted": downloadHosted]
    }

    private func refreshCSVPreview() {
        if !status.working, !status.isArchive, let url = status.source { previewTransfer(url, isArchive: false) }
    }

    var body: some View {
        SettingsPage {
            SettingsPanel(title: "Import & export", icon: "arrow.up.arrow.down", detail: "") {
                transferRow("Import from CSV…", button: "Import…", action: chooseCSV)
                Divider()
                transferRow("Export to CSV…", button: "Export…", action: exportCSV)
                Divider()
                transferRow("Import from Library Archive…", subtitle: "Copy captures from a compatible extracted library archive",
                            button: "Import…", action: chooseArchive)
            }
            .disabled(status.working)
            if status.isArchive {
                if let preview = status.preview {
                    SettingsPanel(title: "Library archive preview", icon: "archivebox", detail: "") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Captures: \(preview.valid) valid · \(preview.invalid) invalid · \(preview.skipped) skipped")
                            if let spaces = preview.spaces {
                                Text("Spaces: \(spaces.valid) new · \(spaces.invalid) invalid · \(spaces.skipped) skipped")
                            }
                            ForEach(Array(preview.problems.enumerated()), id: \.offset) { _, problem in
                                Text(problem).textSelection(.enabled)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 8)
                        Divider()
                        Button("Import Library Archive…") { confirmingArchive = true }
                            .disabled(status.working || (preview.valid == 0 && (preview.spaces?.valid ?? 0) == 0)
                                      || status.previewLibrary != model.spaceDragLibrary)
                            .frame(minHeight: 40)
                    }
                }
            } else if status.source != nil {
                csvPreview(status.preview)
            }
            if status.working || status.message != nil {
                HStack(spacing: 8) {
                    if status.working { ProgressView().controlSize(.small) }
                    if let message = status.message {
                        Text(message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .confirmationDialog("Import Library Archive?", isPresented: $confirmingArchive) {
            Button("Import") { importTransfer() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Copy \(status.preview?.valid ?? 0) captures and create \(status.preview?.spaces?.valid ?? 0) Spaces. The original vault stays read-only.")
        }
        .onChange(of: model.spaceDragLibrary) { _, _ in
            status.preview = nil
            status.source = nil
            status.previewVault = nil
            status.previewLibrary = nil
            status.reviewedCSVOptions = nil
            status.message = nil
            confirmingArchive = false
        }
    }

    private func transferRow(_ title: String, subtitle: String? = nil, button: String,
                             action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(button, action: action).fixedSize().accessibilityLabel(title)
        }
        .padding(.vertical, 8).frame(minHeight: 40)
    }

    private func csvPreview(_ preview: CSVPreview?) -> some View {
        SettingsPanel(title: "CSV preview", icon: "tablecells", detail: "") {
            HStack {
                Text("Duplicates").accessibilityHidden(true)
                Spacer()
                Picker("Duplicates", selection: $duplicates) {
                    Text("Skip").tag("skip")
                    Text("Update").tag("update")
                    Text("Copy").tag("copy")
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
                .disabled(!preserveIDs)
            }
            .frame(minHeight: 40)
            Divider()
            SettingsSwitch(title: "Create missing spaces", isOn: $createSpaces)
            Divider()
            SettingsSwitch(title: "Preserve capture IDs", isOn: $preserveIDs)
            Divider()
            SettingsSwitch(title: "Download hosted notes and files", isOn: $downloadHosted)
            if let preview {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(preview.valid_rows ?? preview.valid) valid · \(preview.invalid) invalid · \(preview.skipped) skipped")
                    ForEach(Array(preview.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem).textSelection(.enabled)
                    }
                    if let assets = preview.hosted_assets, !assets.isEmpty {
                        let origins = Set(assets.compactMap(\.origin)).sorted()
                        Text("Download origins")
                        Text(origins.joined(separator: ", "))
                            .foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
                Divider()
                Button(preview.hosted_assets?.isEmpty == false ? "Download and Import" : "Import Valid Rows", action: importTransfer)
                    .disabled((preview.valid_rows ?? preview.valid) == 0 || status.previewLibrary != model.spaceDragLibrary
                              || status.reviewedCSVOptions != csvOptions)
                    .frame(minHeight: 40)
            } else if !status.working {
                Divider()
                Button("Retry Preview", action: refreshCSVPreview)
                    .frame(minHeight: 40)
            }
        }
        .disabled(status.working)
        .onChange(of: duplicates) { _, _ in refreshCSVPreview() }
        .onChange(of: createSpaces) { _, _ in refreshCSVPreview() }
        .onChange(of: preserveIDs) { _, _ in refreshCSVPreview() }
        .onChange(of: downloadHosted) { _, _ in refreshCSVPreview() }
    }

    private func chooseCSV() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        previewTransfer(url, isArchive: false)
    }

    private func chooseArchive() {
        let panel = NSOpenPanel()
        panel.title = "Choose Extracted Library Archive"
        panel.message = "Select the extracted archive folder containing Library and System."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        previewTransfer(url, isArchive: true)
    }

    private func previewTransfer(_ url: URL, isArchive: Bool) {
        let vault = model.vault
        let library = model.spaceDragLibrary
        status.isArchive = isArchive
        status.preview = nil
        status.source = url
        status.previewVault = nil
        status.previewLibrary = nil
        status.reviewedCSVOptions = nil
        status.message = nil
        status.working = true
        let fields = transferFields(url, isArchive: isArchive)
        let options = csvOptions
        Task {
            defer { status.working = false }
            do {
                let data = try await VaultRPC.call(isArchive ? "archive_preview" : "csv_preview", fields, vault: vault)
                let preview = try JSONDecoder().decode(CSVPreview.self, from: data)
                guard model.vault == vault, model.spaceDragLibrary == library else { return }
                status.preview = preview
                status.previewVault = vault
                status.previewLibrary = library
                if !isArchive { status.reviewedCSVOptions = options }
                status.message = "Preview: \(url.lastPathComponent)"
            } catch {
                guard model.spaceDragLibrary == library else { return }
                status.message = "Preview failed: \(error.localizedDescription)"
            }
        }
    }

    private func importTransfer() {
        guard !status.working, let url = status.source, let vault = status.previewVault, vault == model.vault,
              let library = status.previewLibrary, library == model.spaceDragLibrary,
              status.isArchive || status.reviewedCSVOptions == csvOptions else { return }
        let assets = status.preview?.hosted_assets ?? []
        let operation = status.isArchive ? "archive_import" : "csv_import"
        let importFields = transferFields(url, isArchive: status.isArchive)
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
                guard model.spaceDragLibrary == library else { return }
                status.preview = nil
                status.source = nil
                status.previewVault = nil
                status.previewLibrary = nil
                status.reviewedCSVOptions = nil
                var messages = ["Imported \(result.imported) captures. Skipped \(result.skipped). Invalid \(result.invalid)."]
                if let spaces = result.spaces {
                    messages.append("Imported \(spaces.imported) Spaces. Skipped \(spaces.skipped). Invalid \(spaces.invalid).")
                }
                status.message = (messages + (result.problems ?? [])).joined(separator: "\n")
                if model.vault == vault { model.refresh() }
            } catch {
                guard model.spaceDragLibrary == library else { return }
                status.message = "Import failed: \(error.localizedDescription). Preview the source again before retrying."
                status.preview = nil
                if status.isArchive { status.source = nil }
                status.previewVault = nil
                status.previewLibrary = nil
                status.reviewedCSVOptions = nil
            }
        }
    }

    private func exportCSV() {
        let vault = model.vault
        let library = model.spaceDragLibrary
        let panel = NSSavePanel()
        panel.title = "Export CSV"
        panel.message = "Choose a new folder for the export."
        panel.nameFieldStringValue = "Palette Export"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url, model.spaceDragLibrary == library else { return }
        status.working = true
        status.message = nil
        Task {
            defer { status.working = false }
            do {
                let data = try await VaultRPC.call("csv_export", ["path": destination.path], vault: vault)
                let result = try JSONDecoder().decode(CSVExportResult.self, from: data)
                guard model.spaceDragLibrary == library else { return }
                status.message = "Exported \(result.exported) captures to \(destination.path)."
            } catch {
                guard model.spaceDragLibrary == library else { return }
                status.message = "Export failed: \(error.localizedDescription)"
            }
        }
    }
}
