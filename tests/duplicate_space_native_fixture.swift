import Foundation

@main
struct DuplicateSpaceNativeFixture {
    static func main() throws {
        let json = #"{"id":"capture","title":"Example","kind":"note","body":"Body","url":null,"space":"New space","spaces":["New space","New space"],"space_ids":["space-one","space-two"],"triage":"archive","due_at":null,"tags":[],"preference":"neutral","favorite":false,"inbox":false,"trashed":false,"created_at":1,"file":null}"#
        let capture = try JSONDecoder().decode(Capture.self, from: Data(json.utf8))
        let draft = CaptureDraft(capture)
        precondition(draft.spaces == ["space-one", "space-two"])
        precondition(draft.fields["spaces"] as? [String] == ["space-one", "space-two"])
        let rows = try JSONDecoder().decode([LibraryModel.SpaceAppearance].self, from: Data(#"[{"id":"space-one","name":"New space","color":null,"icon":null,"area":null,"count":1},{"id":"space-two","name":"New space","color":null,"icon":null,"area":null,"count":2}]"#.utf8))
        precondition(rows.map(\.selector) == ["space-one", "space-two"])
        precondition(rows.map(\.name) == ["New space", "New space"])
        precondition(rows.map(\.count) == [1, 2])
        print("Duplicate Space native identity fixture passed")
    }
}
