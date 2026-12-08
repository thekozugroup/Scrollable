import SwiftUI

struct LibraryGoActions {
    let open: (String) -> Void
    let commandBar: () -> Void
    let back: (() -> Void)?
    let forward: (() -> Void)?
    let firstCapture: (() -> Void)?
    let lastCapture: (() -> Void)?
    let selecting: Bool
    let toggleSelection: (() -> Void)?
    let toggleInspector: (() -> Void)?
    let toggleSimilar: (() -> Void)?
    let openGraph: () -> Void
}

struct ReaderGoActions {
    let next: (() -> Void)?
    let previous: (() -> Void)?
}

private struct GoActionsKey: FocusedValueKey {
    typealias Value = LibraryGoActions
}

private struct ReaderGoActionsKey: FocusedValueKey {
    typealias Value = ReaderGoActions
}

extension FocusedValues {
    var libraryGo: LibraryGoActions? {
        get { self[GoActionsKey.self] }
        set { self[GoActionsKey.self] = newValue }
    }

    var readerGo: ReaderGoActions? {
        get { self[ReaderGoActionsKey.self] }
        set { self[ReaderGoActionsKey.self] = newValue }
    }
}

struct LibraryNavigation: Commands {
    @ObservedObject private var shortcuts = ShortcutBindings.shared
    @FocusedValue(\.libraryGo) private var actions
    @FocusedValue(\.readerGo) private var reader

    var body: some Commands {
        CommandMenu("Go") {
            ForEach(ShortcutAction.destinations) { action in
                Button(action.title) { actions?.open(action.title) }
                    .keyboardShortcut(shortcuts.keyboardShortcut(for: action))
                    .disabled(actions == nil)
            }
            Button("Open Library") { actions?.open("Library") }
                .keyboardShortcut(shortcuts.keyboardShortcut(for: .inbox))
                .disabled(actions == nil)
            Divider()
            Button("Command Bar") { actions?.commandBar() }.keyboardShortcut("k").disabled(actions == nil)
            Divider()
            Button("Back") { actions?.back?() }
                .keyboardShortcut(shortcuts.keyboardShortcut(for: .back)).disabled(actions?.back == nil)
            Button("Forward") { actions?.forward?() }
                .keyboardShortcut(shortcuts.keyboardShortcut(for: .forward)).disabled(actions?.forward == nil)
            Divider()
            Button("First Capture") { actions?.firstCapture?() }
                .keyboardShortcut(.upArrow).disabled(actions?.firstCapture == nil)
            Button("Last Capture") { actions?.lastCapture?() }
                .keyboardShortcut(.downArrow).disabled(actions?.lastCapture == nil)
            Button("Next Capture") { reader?.next?() }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .command]).disabled(reader?.next == nil)
            Button("Previous Capture") { reader?.previous?() }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .command]).disabled(reader?.previous == nil)
        }
        CommandGroup(after: .sidebar) {
            Button(actions?.selecting == true ? "Done Selecting" : "Select Captures") { actions?.toggleSelection?() }
                .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(actions?.toggleSelection == nil)
            Button("Capture Details…") { actions?.toggleInspector?() }
                .keyboardShortcut(shortcuts.keyboardShortcut(for: .toggleInfo)).disabled(actions?.toggleInspector == nil)
            Button("Toggle Similar") { actions?.toggleSimilar?() }
                .keyboardShortcut(shortcuts.keyboardShortcut(for: .showSimilar)).disabled(actions?.toggleSimilar == nil)
            Button("Similarity Graph") { actions?.openGraph() }.disabled(actions == nil)
        }
    }
}
