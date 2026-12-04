// Compile with mac/*.swift except ScrollableApp.swift into Fixture.app/Contents/MacOS.
// Place the production helper in Contents/Helpers/scrollable and run with
// SCROLLABLE_VAULT set to the same empty scratch path passed as argv[1].
// The shared runner compiles with SCROLLABLE_FIXTURE and provides a private TMPDIR.
import AppKit
import UniformTypeIdentifiers

@main
struct SpaceDragFixture {
    @MainActor static func main() async throws {
        guard CommandLine.arguments.count == 2 else { throw LibraryFailure("Usage: space_drag_fixture VAULT") }
        let vault = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
        try check(WidgetSnapshot.fallback.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL.path == FileManager.default.temporaryDirectory.standardizedFileURL.path,
                  "Build the fixture with -D SCROLLABLE_FIXTURE")
        let model = LibraryModel()
        try check(model.vault.standardizedFileURL == vault, "Set SCROLLABLE_VAULT to the disposable vault")
        _ = try await VaultRPC.call("add_area", ["name": "Source"], vault: vault)
        _ = try await VaultRPC.call("add_area", ["name": "Target"], vault: vault)
        _ = try await VaultRPC.call("add_space", ["name": "Studio", "area": "Source"], vault: vault)

        model.query = "Synthetic space drag"
        try await waitUntil("initial Space and Areas loaded") {
            model.spaceAppearance["Studio"]?.area == "Source" && model.areas.contains("Target")
        }
        guard let id = model.spaceAppearance["Studio"]?.id else {
            throw LibraryFailure("Missing production Space identity")
        }

        let drag = try await load(LibrarySpaceDrag.provider(spaceID: id, library: model.spaceDragLibrary))
        let foreign = try await load(LibrarySpaceDrag.provider(spaceID: id, library: UUID()))
        try check(LibrarySpaceDrag.spaceID(from: drag, library: model.spaceDragLibrary) == id,
                  "The registered provider must round-trip the Space identity")
        try check(!LibrarySpaceDrag.move(foreign, area: "Target", model: model), "Accepted foreign library")
        try check(!LibrarySpaceDrag.move(drag, area: "Source", model: model), "Accepted same-area drop")
        let original = try await storedSpace(vault)
        try check(original.id == id && original.area == "Source", "Rejected drop changed the vault")

        try check(LibrarySpaceDrag.move(drag, area: "Target", model: model), "Rejected valid move")
        try await waitUntil("valid move refreshed the model") {
            model.spaceAppearance["Studio"]?.area == "Target"
        }
        let moved = try await storedSpace(vault)
        try check(moved.id == id && moved.area == "Target", "Move did not persist the same identity and new Area")
        try check(!LibrarySpaceDrag.move(drag, area: "Target", model: model), "Accepted repeated same-area drop")

        _ = try await VaultRPC.call("delete_space", ["name": "Studio"], vault: vault)
        _ = try await VaultRPC.call("add_space", ["name": "Studio", "area": "Source"], vault: vault)

        // A drop can race with a delete from another process before the model refreshes.
        try check(LibrarySpaceDrag.move(drag, area: "Source", model: model),
                  "Expected stale model to forward the drop to the helper")
        try await waitUntil("helper rejected stale identity") {
            model.error?.contains("Space no longer exists") == true
        }
        model.query = "Reload after recreating Space"
        try await waitUntil("replacement Space loaded") {
            guard let replacement = model.spaceAppearance["Studio"] else { return false }
            return replacement.id != nil && replacement.id != id && replacement.area == "Source"
        }
        try check(!LibrarySpaceDrag.move(drag, area: "Target", model: model), "Accepted stale drag")
        let replacement = try await storedSpace(vault)
        try check(replacement.id != nil && replacement.id != id && replacement.area == "Source",
                  "The replacement was moved by a stale identity")
        model.deleteArea("Source")
        try await waitUntil("deleted Area released its Space") {
            !model.areas.contains("Source") && model.spaceAppearance["Studio"]?.id == replacement.id &&
                model.spaceAppearance["Studio"]?.area == nil
        }
        let afterDeletion = try await storedSpace(vault)
        try check(afterDeletion.id == replacement.id && afterDeletion.area == nil, "Area deletion changed its Space")
        print("Space drag fixture passed: provider, persisted move, foreign library, same Area, stale identity and Area deletion.")
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw LibraryFailure(message) }
    }

    @MainActor private static func load(_ provider: NSItemProvider) async throws -> Data {
        let type = LibrarySpaceDrag.type.identifier
        try check(provider.hasItemConformingToTypeIdentifier(type), "Space drag type missing from provider")
        return try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: type) { data, error in
                if let error { continuation.resume(throwing: error) }
                else if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: LibraryFailure("Provider returned no drag data")) }
            }
        }
    }

    @MainActor private static func waitUntil(_ label: String, _ ready: () -> Bool) async throws {
        for _ in 0..<200 {
            if ready() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw LibraryFailure("Timed out waiting for \(label)")
    }

    private static func storedSpace(_ vault: URL) async throws -> LibraryModel.SpaceAppearance {
        struct Page: Decodable { let spaces: [LibraryModel.SpaceAppearance] }
        let data = try await VaultRPC.call("library_page", [:], vault: vault)
        guard let space = try JSONDecoder().decode(Page.self, from: data).spaces.first(where: { $0.name == "Studio" }) else {
            throw LibraryFailure("Missing Studio in packaged helper response")
        }
        return space
    }
}
