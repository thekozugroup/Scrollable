import Foundation

@main
struct DisplaySortFixtures {
    @MainActor
    static func main() {
        precondition(ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] != nil)

        let model = LibraryModel()
        precondition(model.captureFilter["sort"] == "newest")
        precondition(!model.availableSorts.contains(.relevance))
        for order in model.availableSorts {
            model.sort = order
            precondition(model.captureFilter["sort"] == order.rawValue)
        }
        precondition(LibrarySort.titleDescending.rawValue == "title_desc")
        precondition(LibrarySort.oldestUpdated.rawValue == "updated_asc")
        precondition(LibrarySort.oldestOpened.rawValue == "opened_asc")
        precondition(LibraryModel().sort == .newest)

        model.sort = .titleDescending
        model.kind = "note"
        precondition(model.sort == .titleDescending)
        model.query = "fixture"
        precondition(model.availableSorts.contains(.relevance))
        precondition(model.captureFilter["sort"] == "relevance")
        model.sort = .oldestOpened
        model.query = "fixture revised"
        precondition(model.sort == .oldestOpened)
        model.shuffleCaptures()
        model.undoShuffle()
        precondition(model.sort == .oldestOpened)
        model.query = ""
        precondition(model.sort == .titleDescending)

        model.shuffleCaptures()
        let seed = model.shuffleSeed
        model.query = "fixture"
        model.shuffleCaptures()
        model.query = " "
        precondition(model.sort == .shuffle && model.shuffleSeed == seed)
        model.shuffleCaptures()
        precondition(model.shuffleSeed != seed)
        model.undoShuffle()
        precondition(model.sort == .titleDescending)

        model.resetSortForNavigation()
        precondition(model.captureFilter["sort"] == "newest")
        model.query = "fixture"
        model.sort = .oldestOpened
        model.resetSortForNavigation()
        precondition(model.query == "fixture" && model.captureFilter["sort"] == "newest")
        model.query = ""
        precondition(model.sort == .newest)
        print("Display sort routing, navigation resets, search, and shuffle passed")
    }
}
