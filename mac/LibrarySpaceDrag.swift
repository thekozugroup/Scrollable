import AppKit
import UniformTypeIdentifiers

enum LibrarySpaceDrag {
    static let type = UTType(exportedAs: "org.thekozugroup.scrollable.space-drag")
    private static let processToken = UUID()

    struct Payload: Codable {
        fileprivate let process: UUID
        fileprivate let library: UUID
        let spaceID: String
    }

    static func provider(spaceID: String, library: UUID) -> NSItemProvider {
        let payload = Payload(process: processToken, library: library, spaceID: spaceID)
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { completion in
            do { completion(try JSONEncoder().encode(payload), nil) }
            catch { completion(nil, error) }
            return nil
        }
        return provider
    }

    static func spaceID(from data: Data, library: UUID) -> String? {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.process == processToken, payload.library == library,
              !payload.spaceID.isEmpty else { return nil }
        return payload.spaceID
    }

    @MainActor
    static func move(_ data: Data, area: String, model: LibraryModel) -> Bool {
        guard let id = spaceID(from: data, library: model.spaceDragLibrary),
              model.areas.contains(area),
              let space = model.spaceAppearance.values.first(where: { $0.id == id }),
              space.area != area else { return false }
        model.moveSpace(id: id, to: area)
        return true
    }
}
