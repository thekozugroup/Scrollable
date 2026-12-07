// Build in an isolated app bundle with the normal helper and a synthetic ranker.
// The ranker waits for cancellation for "ocean" and succeeds immediately for "orchard".
import Darwin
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
        try await waitUntil { (try? String(contentsOf: started, encoding: .utf8)).flatMap(Int32.init) != nil }
        let worker = try String(contentsOf: started, encoding: .utf8)
        guard let pid = Int32(worker), pid > 0 else { throw LibraryFailure("Invalid ranker PID") }
        model.query = "orchard"
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        precondition(model.totalCount == 1)
        precondition(model.captureArguments["meaning_ids"] as? [String] == [id])
        precondition(model.searchCounts?.words == 0 && model.searchCounts?.meaning == 1)
        try await waitUntil(attempts: 80) {
            kill(pid, 0) == -1 && errno == ESRCH
        }
        precondition(model.query == "orchard" && model.items.map(\.id) == [id])
        model.resultSource = .words
        try await waitUntil { !model.loading && model.items.isEmpty }
        precondition(model.searchCounts?.meaning == 1)
        model.resultSource = .meaning
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        precondition(model.captureArguments["meaning_only"] as? Bool == true)
        model.setMeaningThreshold(0.95)
        try await waitUntil { !model.loading && model.items.isEmpty }
        precondition(model.searchCounts == nil || model.searchCounts?.meaning == 0)
        precondition(LibraryModel(vault: model.vault).meaningThreshold == 0.95)
        model.setMeaningThreshold(0.75)
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        model.resultSource = .all
        model.query = "fruit"
        model.setMeaningThreshold(0.95)
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        precondition(model.searchCounts?.words == 1 && model.searchCounts?.meaning == 0)
        model.setMeaningThreshold(0.75)
        model.query = "orchard"
        model.useMeaningInLibrary = false
        try await waitUntil { !model.loading && model.items.isEmpty }
        precondition(model.captureArguments["meaning_ids"] == nil)
        model.query = ""
        model.meaningFilter = "orchard"
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        precondition(model.sort == .relevance && !model.useMeaningInLibrary)
        precondition(model.captureArguments["meaning_filter_ids"] as? [String] == [id])
        model.query = "ocean"
        try await waitUntil { !model.loading && model.items.isEmpty }
        model.query = ""
        model.meaningFilter = nil
        try await waitUntil { !model.loading && model.items.map(\.id) == [id] }
        precondition(model.sort == .newest && model.captureArguments["meaning_filter_ids"] == nil)
        print("Library meaning fixture passed: semantic-only hit, stale request cancellation, threshold refresh, word fallback, and explicit Meaning.")
    }

    @MainActor private static func waitUntil(attempts: Int = 240, _ predicate: () -> Bool) async throws {
        for _ in 0..<attempts {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw LibraryFailure("Timed out waiting for Library search fixture")
    }
}
