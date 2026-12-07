import AppKit
import UniformTypeIdentifiers

enum LibraryStackTransfer {
    static let type = UTType(exportedAs: "org.thekozugroup.scrollable.stack-captures")
    static let pasteboardType = NSPasteboard.PasteboardType(type.identifier)
    private static let process = UUID()

    enum Target {
        case capture(String)
        case stack(String)
    }

    private struct Payload: Codable {
        let process: UUID
        let library: UUID
        let ids: [String]
    }

    static func data(ids: [String], library: UUID) -> Data? {
        try? JSONEncoder().encode(Payload(process: process, library: library, ids: ids))
    }

    static func provider(ids: [String], library: UUID) -> NSItemProvider {
        let encoded = data(ids: ids, library: library)
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { complete in
            complete(encoded, nil)
            return nil
        }
        return provider
    }

    static func write(ids: [String], library: UUID, markdown: String, to pasteboard: NSPasteboard) -> Bool {
        guard let encoded = data(ids: ids, library: library) else { return false }
        let item = NSPasteboardItem()
        guard item.setString(markdown, forType: .string), item.setData(encoded, forType: pasteboardType) else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    static func read(from pasteboard: NSPasteboard) -> Data? {
        pasteboard.data(forType: pasteboardType)
    }

    struct Route {
        let operation: String
        let ids: [String]
        let stack: String?

        var arguments: [String: Any] {
            var fields: [String: Any] = ["ids": ids]
            fields["stack"] = stack
            return fields
        }
    }

    static func captureIDs(from data: Data, library: UUID) -> [String]? {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.process == process, payload.library == library,
              !payload.ids.isEmpty, payload.ids.allSatisfy({ !$0.isEmpty }) else { return nil }
        var seen = Set<String>()
        return payload.ids.filter { seen.insert($0).inserted }
    }

    static func route(_ data: Data, library: UUID, target: Target, membership: [String: String]) -> Route? {
        guard let ids = captureIDs(from: data, library: library) else { return nil }
        switch target {
        case let .capture(id):
            guard !ids.contains(id) else { return nil }
            if let stack = membership[id] { return routeToStack(stack, ids: ids, membership: membership) }
            return Route(operation: "create_stack", ids: [id] + ids, stack: nil)
        case let .stack(id):
            return routeToStack(id, ids: ids, membership: membership)
        }
    }

    private static func routeToStack(_ stack: String, ids: [String], membership: [String: String]) -> Route? {
        guard membership.values.contains(stack) else { return nil }
        let additions = ids.filter { membership[$0] != stack }
        guard !additions.isEmpty else { return nil }
        return Route(operation: "append_stack", ids: additions, stack: stack)
    }
}
