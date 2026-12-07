import Darwin
import Foundation
import WidgetKit

@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()
    private var refreshTask: Task<Void, Never>?
    private var revision = 0
    private var publishedVault: URL?

    func clear() throws {
        refreshTask?.cancel()
        revision += 1
        publishedVault = nil
        defer { WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind) }
        // Attempt both destinations so a preview snapshot cannot survive adoption of a group.
        var firstError: Error?
        for file in [WidgetSnapshot.fallback, WidgetSnapshot.groupFile].compactMap({ $0 }) {
            do { try WidgetSnapshotWriter.remove(from: file) }
            catch { if firstError == nil { firstError = error } }
        }
        if let firstError { throw firstError }
    }

    func refresh(model: LibraryModel) {
        let vault = model.vault
        let token = WidgetSnapshot.vaultToken(for: vault)
        do {
            guard UserDefaults.standard.bool(forKey: WidgetSnapshot.enabledKey) else {
                try clear()
                return
            }
            if publishedVault != vault {
                let file = WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback
                // Keep a same-vault snapshot available for cold-launch widget links.
                if let previous = publishedVault, previous != vault {
                    try clear()
                } else if (try? WidgetSnapshot.read(from: file).vaultToken) != token {
                    try clear()
                }
                publishedVault = vault
            }
        } catch {
            model.error = "Could not clear widget data: \(error.localizedDescription)"
            return
        }
        revision += 1
        let current = revision
        let includeCovers = UserDefaults.standard.bool(forKey: WidgetSnapshot.coversKey)
        refreshTask?.cancel()
        refreshTask = Task {
            do {
                let data = try await VaultRPC.call("widget_candidates", [:], vault: vault)
                try Task.checkCancellation()
                let payload = try await Self.makeSnapshot(data, token: token, vault: vault, includeCovers: includeCovers)
                guard revision == current, model.vault == vault, UserDefaults.standard.bool(forKey: WidgetSnapshot.enabledKey) else { return }
                guard WidgetSnapshot.vaultToken(for: vault) == token else {
                    try clear()
                    return
                }
                try WidgetSnapshotWriter.write(payload, to: WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback)
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind)
            } catch {
                if revision == current { model.error = "Could not update widget: \(error.localizedDescription)" }
            }
        }
    }

    nonisolated static func makeSnapshot(_ data: Data, token: String, vault: URL, includeCovers: Bool) async throws -> WidgetSnapshot {
        struct Candidate: Decodable {
            let id: String
            let title: String
            let created_at: Int64
            let cover_file: String?
        }
        struct Candidates: Decodable {
            let captures: [Candidate]
            let inbox_count: Int
        }
        let rows = try JSONDecoder().decode(Candidates.self, from: data)
        var captures: [SharedCapture] = []
        for row in rows.captures.prefix(16) {
            try Task.checkCancellation()
            let jpeg = includeCovers ? row.cover_file.flatMap { WidgetCover.jpeg(named: $0, in: vault) } : nil
            captures.append(SharedCapture(id: row.id, title: String(row.title.unicodeScalars.prefix(160)),
                                          createdAt: Date(timeIntervalSince1970: Double(row.created_at)), coverJPEG: jpeg))
        }
        return WidgetSnapshot(vaultToken: token, captures: captures, inboxCount: rows.inbox_count)
    }

    func captureID(for url: URL, vault: URL) -> String? {
        guard UserDefaults.standard.bool(forKey: WidgetSnapshot.enabledKey),
              let snapshot = try? WidgetSnapshot.read(from: WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback) else { return nil }
        return snapshot.captureID(for: url, controllingVault: vault)
    }
}
