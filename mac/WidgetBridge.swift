import Darwin
import Foundation
import WidgetKit

@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()
    private var revision = 0
    private var publishedVault: URL?

    func clear() throws {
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
        Task {
            do {
                let data = try await VaultRPC.call("list", ["scope": "all", "limit": 100, "sort": "oldest"], vault: vault)
                let captures = try JSONDecoder().decode([Capture].self, from: data)
                let counts = try JSONDecoder().decode([String: Int].self, from: await VaultRPC.call("scope_counts", [:], vault: vault))
                guard revision == current, model.vault == vault, UserDefaults.standard.bool(forKey: WidgetSnapshot.enabledKey) else { return }
                guard WidgetSnapshot.vaultToken(for: vault) == token else {
                    try clear()
                    return
                }
                let selections = captures.map {
                    SharedCapture(id: $0.id, title: String($0.title.prefix(160)),
                                  createdAt: Date(timeIntervalSince1970: Double($0.created_at)))
                }
                let payload = WidgetSnapshot(vaultToken: token, captures: selections,
                                             inboxCount: counts["inbox"] ?? 0)
                try WidgetSnapshotWriter.write(payload, to: WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback)
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind)
            } catch {
                if revision == current { model.error = "Could not update widget: \(error.localizedDescription)" }
            }
        }
    }

    func captureID(for url: URL, vault: URL) -> String? {
        guard UserDefaults.standard.bool(forKey: WidgetSnapshot.enabledKey),
              let snapshot = try? WidgetSnapshot.read(from: WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback) else { return nil }
        return snapshot.captureID(for: url, controllingVault: vault)
    }
}
