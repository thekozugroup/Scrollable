import SwiftUI

struct LibraryGoActions {
    let open: (String) -> Void
    let commandBar: () -> Void
    let back: (() -> Void)?
    let forward: (() -> Void)?
    let step: (Int) -> Void
}

private struct GoActionsKey: FocusedValueKey {
    typealias Value = LibraryGoActions
}

extension FocusedValues {
    var libraryGo: LibraryGoActions? {
        get { self[GoActionsKey.self] }
        set { self[GoActionsKey.self] = newValue }
    }
}

struct LibraryNavigation: Commands {
    @FocusedValue(\.libraryGo) private var actions

    var body: some Commands {
        CommandMenu("Go") {
            ForEach(Array(LibraryCommand.destinations.enumerated()), id: \.offset) { index, name in
                Button(name) { actions?.open(name) }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                    .disabled(actions == nil)
            }
            Divider()
            Button("Command Bar") { actions?.commandBar() }.keyboardShortcut("k").disabled(actions == nil)
            Divider()
            Button("Back") { actions?.back?() }.keyboardShortcut("[").disabled(actions?.back == nil)
            Button("Forward") { actions?.forward?() }.keyboardShortcut("]").disabled(actions?.forward == nil)
            Divider()
            Button("Next Capture") { actions?.step(1) }.disabled(actions == nil)
            Button("Previous Capture") { actions?.step(-1) }.disabled(actions == nil)
        }
    }
}
