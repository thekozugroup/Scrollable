import AppKit
import UniformTypeIdentifiers

@main
struct StackDragFixture {
    @MainActor static func main() async throws {
        guard let path = ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] else {
            throw LibraryFailure("Set SCROLLABLE_VAULT to an empty disposable vault")
        }
        let vault = URL(fileURLWithPath: path, isDirectory: true)
        let library = UUID()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }

        let a = try await save("A", vault)
        let b = try await save("B", vault)
        let c = try await save("C", vault)
        let d = try await save("D", vault)
        let provider = LibraryStackTransfer.provider(ids: [b], library: library)
        precondition(!provider.hasItemConformingToTypeIdentifier("public.url"))
        precondition(!provider.hasItemConformingToTypeIdentifier("public.plain-text"))
        let drag = try await load(provider)
        let files = vault.appendingPathComponent("files", isDirectory: true)
        let original = files.appendingPathComponent("Reference #1.png")
        try Data([1, 2, 3]).write(to: original)
        let record = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call("save", ["title": "Export"], vault: vault))
        func transfer(file: URL? = nil, link: String? = nil) throws -> NSItemProvider {
            var fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as! [String: Any]
            fields["file"] = file?.path
            fields["url"] = link
            fields["body"] = "Reference note"
            let capture = try JSONDecoder().decode(Capture.self, from: JSONSerialization.data(withJSONObject: fields))
            let value = CaptureDrag(capture, vault: vault, payload: drag)
            let provider = NSItemProvider()
            provider.register(value)
            return provider
        }
        let image = try transfer(file: original)
        let bytes = try await load(image, type: UTType.fileURL.identifier)
        precondition(URL(dataRepresentation: bytes, relativeTo: nil)?.path == original.path)
        let privateData = try await load(image)
        precondition(privateData == drag)
        let url = try await load(transfer(link: "https://example.org/design"), type: UTType.url.identifier)
        precondition(String(decoding: url, as: UTF8.self) == "https://example.org/design")
        let note = try await load(transfer(), type: UTType.utf8PlainText.identifier)
        precondition(String(decoding: note, as: UTF8.self) == "Reference note")
        let alias = files.appendingPathComponent("redirect")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: original)
        for invalid in [alias, vault.appendingPathComponent("scrollable.sqlite3"), files, files.appendingPathComponent("missing")] {
            let forbidden = try transfer(file: invalid)
            precondition(!forbidden.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier))
        }
        precondition(LibraryStackTransfer.route(drag, library: UUID(), target: .capture(a), membership: [:]) == nil)
        precondition(LibraryStackTransfer.route(drag, library: library, target: .capture(b), membership: [:]) == nil)
        let create = LibraryStackTransfer.route(drag, library: library, target: .capture(a), membership: [:])!
        precondition(create.operation == "create_stack" && create.ids == [a, b])
        _ = try await VaultRPC.call(create.operation, create.arguments, vault: vault)
        let first = try await details(vault)
        let stack = first[0].id

        precondition(LibraryStackTransfer.write(ids: [d, b, c, d], library: library,
                                                markdown: "# Synthetic", to: board))
        precondition(board.string(forType: .string) == "# Synthetic")
        let paste = LibraryStackTransfer.read(from: board)!
        let map = [a: stack, b: stack]
        precondition(LibraryStackTransfer.route(paste, library: library, target: .stack("missing"), membership: map) == nil)
        precondition(LibraryStackTransfer.route(paste, library: UUID(), target: .stack(stack), membership: map) == nil)
        let append = LibraryStackTransfer.route(paste, library: library, target: .stack(stack), membership: map)!
        precondition(append.operation == "append_stack" && append.ids == [d, c])
        _ = try await VaultRPC.call(append.operation, append.arguments, vault: vault)
        let appended = try await details(vault)
        precondition(appended[0].members == [a, b, d, c])

        let e = try await save("E", vault)
        let f = try await save("F", vault)
        _ = try await VaultRPC.call("create_stack", ["ids": [e, f]], vault: vault)
        let moveData = LibraryStackTransfer.data(ids: [e, f], library: library)!
        let move = LibraryStackTransfer.route(moveData, library: library, target: .stack(stack), membership: map)!
        _ = try await VaultRPC.call(move.operation, move.arguments, vault: vault)
        let moved = try await details(vault)
        precondition(moved.count == 1 && moved[0].members == [a, b, d, c, e, f])

        let g = try await save("G", vault)
        let h = try await save("H", vault)
        let staleData = LibraryStackTransfer.data(ids: [h, g], library: library)!
        let stale = LibraryStackTransfer.route(staleData, library: library, target: .stack(stack), membership: map)!
        _ = try await VaultRPC.call("update", ["id": g, "trashed": true], vault: vault)
        do {
            _ = try await VaultRPC.call(stale.operation, stale.arguments, vault: vault)
            preconditionFailure("Accepted a trashed capture from stale paste")
        } catch {
            let unchanged = try await details(vault)
            precondition(unchanged[0].members == moved[0].members)
        }
        print("File, link, text, stack drag and private pasteboard routing passed")
    }

    private struct Detail: Decodable { let id: String; let members: [String] }

    private static func details(_ vault: URL) async throws -> [Detail] {
        let data = try await VaultRPC.call("list_stack_details", [:], vault: vault)
        return try JSONDecoder().decode([Detail].self, from: data)
    }

    private static func save(_ title: String, _ vault: URL) async throws -> String {
        let data = try await VaultRPC.call("save", ["title": title], vault: vault)
        return try JSONDecoder().decode(Capture.self, from: data).id
    }

    private static func load(_ provider: NSItemProvider, type: String = LibraryStackTransfer.type.identifier) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? LibraryFailure("Missing drag data")) }
            }
        }
    }
}
