// Build in an isolated app bundle with the normal helper and a synthetic ranker.
// The ranker blocks briefly for "ocean" and succeeds immediately for "orchard".
import Foundation

@main
struct LibraryMeaningNativeFixture {
    @MainActor static func main() async throws {
        let model = LibraryModel()
        let saved = try await VaultRPC.call("save", ["title": "Fruit from a tree"], vault: model.vault)
        let id = try JSONDecoder().decode(Capture.self, from: saved).id
        model.useMeaningInLibrary = true
        model.query = "ocean"
        // The fixture ranker writes this marker before waiting.
        let started = model.vault.appendingPathComponent("ocean-started")
        try await waitUntil { FileManager.default.fileExists(atPath: started.path) }
        model.query = "orchard"
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        precondition(model.totalCount == 1)
        precondition(model.captureArguments["meaning_ids"] as? [String] == [id])
        try await Task.sleep(for: .milliseconds(750))
        precondition(model.query == "orchard" && model.items.map(\.id) == [id])
        model.useMeaningInLibrary = false
        try await waitUntil { !model.loading && model.items.isEmpty }
        precondition(model.captureArguments["meaning_ids"] == nil)
        print("Library meaning fixture passed: semantic-only hit, stale request cancellation, word fallback.")
    }

    @MainActor private static func waitUntil(_ predicate: () -> Bool) async throws {
        for _ in 0..<240 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw LibraryFailure("Timed out waiting for Library search fixture")
    }
}
