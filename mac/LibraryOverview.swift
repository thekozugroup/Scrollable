import AppKit
import SwiftUI

@MainActor
struct LibraryOverview: View {
    @ObservedObject var model: LibraryModel
    let title: String
    let close: () -> Void
    struct TrashActions {
        let restore: () -> Void
        let deleteLabel: String
        let delete: () -> Void
        let busy: Bool
    }
    let trashActions: TrashActions?
    @ObservedObject private var backups: BackupCoordinator
    @State private var bytes: Int64?
    @State private var backupError: String?

    init(model: LibraryModel, title: String, close: @escaping () -> Void, trashActions: TrashActions? = nil) {
        self.model = model
        self.title = title
        self.close = close
        self.trashActions = trashActions
        backups = BackupCoordinator.shared(for: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.headline).lineLimit(1)
                Spacer()
                Button(action: close) {
                    Label("Close Inspector", systemImage: "xmark").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LabeledContent("Captures", value: model.totalCount.formatted())
                    LabeledContent("File size", value: bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "—")
                    if model.totalCount == 0 && !model.loading {
                        Text("This view has no captures.").foregroundStyle(.secondary)
                    }
                    if let trashActions {
                        Group {
                            Button("Restore All", systemImage: "arrow.uturn.backward", action: trashActions.restore)
                            Button(trashActions.deleteLabel, systemImage: "trash", role: .destructive, action: trashActions.delete)
                        }
                        .disabled(trashActions.busy || model.loading || model.scopeCounts["trash", default: 0] == 0)
                    }
                    Divider()
                    Text("Vault").font(.headline)
                    LabeledContent("Location", value: model.vault.lastPathComponent).help(model.vault.path)
                    LabeledContent("Last backup", value: backups.lastBackup?.formatted(date: .abbreviated, time: .shortened) ?? "None")
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.vault]) }
                    Button("Back Up…") {
                        Task {
                            do { _ = try await backups.manualBackup() }
                            catch { backupError = error.localizedDescription }
                        }
                    }
                    .disabled(backups.working)
                }
                .padding(14)
            }
        }
        .task(id: model.vault.appendingPathComponent(String(model.overviewRevision))) {
            bytes = nil
            let value = try? await model.overviewFileBytes()
            if !Task.isCancelled { bytes = value }
        }
        .alert("Backup Failed", isPresented: Binding(get: { backupError != nil }, set: { if !$0 { backupError = nil } })) {
            Button("OK") { backupError = nil }
        } message: { Text(backupError ?? "") }
    }
}
