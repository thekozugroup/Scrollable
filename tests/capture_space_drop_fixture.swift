import AppKit

@main
struct CaptureSpaceDropFixture {
    @MainActor static func main() async throws {
        let vault = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let library = UUID()
        _ = try await VaultRPC.call("add_space", ["name": "Target"], vault: vault)
        let page = try await VaultRPC.call("library_page", [:], vault: vault)
        let target = try JSONDecoder().decode(Page.self, from: page).spaces.first { $0.name == "Target" }!.id!
        var ids: [String] = []
        for title in ["First", "Second", "Unselected"] {
            let data = try await VaultRPC.call("save", ["title": title, "spaces": ["Source"]], vault: vault)
            ids.append(try JSONDecoder().decode(Capture.self, from: data).id)
        }
        let provider = LibraryStackTransfer.provider(ids: [ids[1], ids[0], ids[1]], library: library)
        precondition(!provider.hasItemConformingToTypeIdentifier(LibrarySpaceDrag.type.identifier))
        precondition(!provider.hasItemConformingToTypeIdentifier("public.file-url"))
        let payload: Data = try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: LibraryStackTransfer.type.identifier) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? LibraryFailure("Capture drag data missing")) }
            }
        }
        precondition(LibraryStackTransfer.captureIDs(from: payload, library: UUID()) == nil)
        let selection = LibraryStackTransfer.captureIDs(from: payload, library: library)
        precondition(selection == [ids[1], ids[0]])
        for (additive, expected) in [(true, ["Source", "Target"]), (false, ["Target"])] {
            _ = try await VaultRPC.call("assign_space", ["id": target, "ids": selection!, "additive": additive], vault: vault)
            for (index, id) in ids.enumerated() {
                let data = try await VaultRPC.call("read", ["id": id], vault: vault)
                let capture = try JSONDecoder().decode(Capture.self, from: data)
                precondition(capture.spaces == (index == 2 ? ["Source"] : expected))
            }
        }
        print("Capture-to-Space fixture passed: ordered payload, vault isolation, append, replace, and unselected control.")
    }

    private struct Page: Decodable { let spaces: [LibraryModel.SpaceAppearance] }
}
