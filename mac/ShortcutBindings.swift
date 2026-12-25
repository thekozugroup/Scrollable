import AppKit
import Carbon
import SwiftUI

struct ShortcutBinding: Codable, Hashable {
    let keyCode: UInt32
    let modifiers: UInt32
    let key: String

    private static let modifierLabels: [(UInt32, String, SwiftUI.EventModifiers)] = [
        (UInt32(controlKey), "⌃", .control), (UInt32(optionKey), "⌥", .option),
        (UInt32(shiftKey), "⇧", .shift), (UInt32(cmdKey), "⌘", .command)
    ]

    init(_ code: Int, _ key: String, _ modifiers: Int = cmdKey) {
        keyCode = UInt32(code)
        self.key = key
        self.modifiers = UInt32(modifiers)
    }

    init?(event: NSEvent) {
        guard event.keyCode != kVK_Escape,
              let key = (event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers)?.lowercased(),
              key.count == 1 else { return nil }
        let flags = event.modifierFlags
        var modifiers = 0
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        if flags.contains(.command) { modifiers |= cmdKey }
        guard modifiers != 0 else { return nil }
        self.init(Int(event.keyCode), key, modifiers)
    }

    var label: String {
        keycaps.joined()
    }

    var keycaps: [String] {
        Self.modifierLabels.filter { modifiers & $0.0 != 0 }.map(\.1) + [keyLabel]
    }

    private var keyLabel: String {
        switch keyCode {
        case UInt32(kVK_Space): return "Space"
        case UInt32(kVK_Return), UInt32(kVK_ANSI_KeypadEnter): return "↩"
        case UInt32(kVK_Tab): return "⇥"
        case UInt32(kVK_Delete): return "⌫"
        case UInt32(kVK_ForwardDelete): return "⌦"
        case UInt32(kVK_LeftArrow): return "←"
        case UInt32(kVK_RightArrow): return "→"
        case UInt32(kVK_UpArrow): return "↑"
        case UInt32(kVK_DownArrow): return "↓"
        default:
            if let scalar = key.unicodeScalars.first, (0xF704...0xF726).contains(scalar.value) {
                return "F\(scalar.value - 0xF703)"
            }
            return key.uppercased()
        }
    }

    var keyboardShortcut: KeyboardShortcut? {
        guard let character = key.first, key.count == 1 else { return nil }
        let flags = Self.modifierLabels.reduce(into: SwiftUI.EventModifiers()) {
            if modifiers & $1.0 != 0 { $0.insert($1.2) }
        }
        return KeyboardShortcut(KeyEquivalent(character), modifiers: flags)
    }

    func conflicts(with other: Self) -> Bool {
        modifiers == other.modifiers && (keyCode == other.keyCode || key == other.key)
    }

    var isValid: Bool {
        let supportedModifiers = UInt32(cmdKey | controlKey | optionKey | shiftKey)
        return key.count == 1 && keyCode < 128 && keyCode != UInt32(kVK_Escape)
            && modifiers != 0 && modifiers & ~supportedModifiers == 0
    }
}

enum ShortcutAction: String, CaseIterable, Identifiable {
    case library, graph, starred, tags, trash, spaces
    case createCapture, back, forward, search
    case toggleSidebar, toggleInfo, showSimilar, filters, layoutAndSorting
    case quickCapture, spotlightSearch, quickScreenshot, quickNote, quickLink, quickMedia

    static let groups: [(String, [Self])] = [
        ("Navigation", destinations),
        ("Toolbar", [.createCapture, .back, .forward, .search]),
        ("Panels and layout", [.toggleSidebar, .toggleInfo, .showSimilar, .filters, .layoutAndSorting]),
        ("Global capture", globals)
    ]
    static let destinations: [Self] = [.library, .starred, .tags, .graph, .trash, .spaces]
    static let globals: [Self] = [.quickCapture, .spotlightSearch, .quickScreenshot, .quickNote, .quickLink, .quickMedia]

    var id: Self { self }

    var title: String {
        switch self {
        case .library: return "Library"
        case .graph: return "Similarity Graph"
        case .starred: return "Starred"
        case .tags: return "Tags"
        case .trash: return "Trash"
        case .spaces: return "Spaces"
        case .createCapture: return "Create capture"
        case .back: return "Back"
        case .forward: return "Forward"
        case .search: return "Search"
        case .toggleSidebar: return "Toggle sidebar"
        case .toggleInfo: return "Capture details"
        case .showSimilar: return "Show similar"
        case .filters: return "Filters"
        case .layoutAndSorting: return "Layout and sorting"
        case .quickCapture: return "Quick capture"
        case .spotlightSearch: return "Spotlight search"
        case .quickScreenshot: return "Quick screenshot"
        case .quickNote: return "Quick note"
        case .quickLink: return "Quick link"
        case .quickMedia: return "Quick media"
        }
    }

    var defaultBinding: ShortcutBinding? {
        switch self {
        case .library: return ShortcutBinding(kVK_ANSI_1, "1")
        case .graph: return ShortcutBinding(kVK_ANSI_2, "2")
        case .starred: return ShortcutBinding(kVK_ANSI_3, "3")
        case .tags: return ShortcutBinding(kVK_ANSI_4, "4")
        case .trash: return ShortcutBinding(kVK_ANSI_5, "5")
        case .spaces: return ShortcutBinding(kVK_ANSI_6, "6")
        case .createCapture: return ShortcutBinding(kVK_ANSI_N, "n")
        case .back: return ShortcutBinding(kVK_ANSI_LeftBracket, "[")
        case .forward: return ShortcutBinding(kVK_ANSI_RightBracket, "]")
        case .search: return ShortcutBinding(kVK_ANSI_F, "f")
        case .toggleSidebar: return ShortcutBinding(kVK_ANSI_B, "b")
        case .toggleInfo: return ShortcutBinding(kVK_ANSI_Backslash, "\\")
        case .showSimilar: return ShortcutBinding(kVK_ANSI_Backslash, "\\", cmdKey | shiftKey)
        case .filters: return ShortcutBinding(kVK_ANSI_Slash, "/")
        case .layoutAndSorting: return ShortcutBinding(kVK_ANSI_L, "l")
        case .quickCapture: return ShortcutBinding(kVK_ANSI_C, "c", cmdKey | shiftKey)
        case .spotlightSearch: return ShortcutBinding(kVK_ANSI_F, "f", cmdKey | shiftKey)
        case .quickScreenshot: return ShortcutBinding(kVK_ANSI_2, "2", cmdKey | shiftKey)
        case .quickNote, .quickLink, .quickMedia: return nil
        }
    }
}

@MainActor
final class ShortcutBindings: ObservableObject {
    static let shared = ShortcutBindings()
    private static let preference = "customKeyboardShortcuts"
    private static let reserved: Set<String> = [
        "⌘A", "⌘C", "⌘H", "⌘K", "⌘M", "⌘Q", "⌘R", "⌘V", "⌘W", "⌘X", "⌘Z", "⌘,",
        "⇧⌘Z", "⇧⌘R", "⇧⌘S", "⇧⌘I", "⌥⌘O", "⌥⌘H", "⌘↑", "⌘↓", "⌥⌘←", "⌥⌘→"
    ]

    private let defaults: UserDefaults
    @Published private var overrides: [String: ShortcutBinding?]
    @Published private(set) var failures: [ShortcutAction: String] = [:]
    private weak var captureShortcuts: CaptureShortcuts?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.preference),
           let stored = try? JSONDecoder().decode([String: ShortcutBinding?].self, from: data) {
            var valid = stored.filter { ShortcutAction(rawValue: $0.key) != nil && ($0.value?.isValid ?? true) }
            // Preserve custom bindings from when Inbox was a second route to Library.
            if valid["library"] == nil, let legacy = stored["inbox"] ?? nil, legacy.isValid {
                valid["library"] = legacy
            }
            if valid["graph"] == nil, let graph = ShortcutAction.graph.defaultBinding,
               valid.values.contains(where: { $0?.conflicts(with: graph) == true }) {
                valid.updateValue(nil, forKey: "graph")
            }
            overrides = valid
        } else {
            overrides = [:]
        }
    }

    func attach(_ controller: CaptureShortcuts) {
        captureShortcuts = controller
        failures = controller.load(globalBindings(overrides))
    }

    func binding(for action: ShortcutAction) -> ShortcutBinding? {
        overrides[action.rawValue] ?? action.defaultBinding
    }

    func keyboardShortcut(for action: ShortcutAction) -> KeyboardShortcut? {
        binding(for: action)?.keyboardShortcut
    }

    func set(_ binding: ShortcutBinding?, for action: ShortcutAction) -> String? {
        if let binding {
            guard binding.isValid else { return "Add a modifier and a key." }
            if Self.reserved.contains(binding.label) { return "This shortcut is used by an app command." }
            if let other = ShortcutAction.allCases.first(where: {
                $0 != action && self.binding(for: $0).map { $0.conflicts(with: binding) } == true
            }) { return "Already used by \(other.title)" }
        }
        var next = overrides
        if binding == action.defaultBinding { next.removeValue(forKey: action.rawValue) }
        else { next.updateValue(binding, forKey: action.rawValue) }
        if ShortcutAction.globals.contains(action) {
            if let error = captureShortcuts?.apply(binding, for: action) { return error }
            failures.removeValue(forKey: action)
        }
        save(next)
        return nil
    }

    func resetApp() -> String? {
        let globals = globalBindings(overrides)
        let appActions = ShortcutAction.allCases.filter { !ShortcutAction.globals.contains($0) }
        for action in appActions {
            if let binding = action.defaultBinding, let conflict = ShortcutAction.globals.first(where: {
                globals[$0]?.conflicts(with: binding) == true
            }) { return "Change \(conflict.title) before restoring \(action.title)." }
        }
        let next = overrides.filter { key, _ in ShortcutAction.globals.contains { $0.rawValue == key } }
        save(next)
        return nil
    }

    func beginRecording() { captureShortcuts?.beginRecording() }
    func endRecording() { captureShortcuts?.endRecording() }

    private func globalBindings(_ settings: [String: ShortcutBinding?]) -> [ShortcutAction: ShortcutBinding] {
        var result: [ShortcutAction: ShortcutBinding] = [:]
        for action in ShortcutAction.globals { result[action] = settings[action.rawValue] ?? action.defaultBinding }
        return result
    }

    private func save(_ next: [String: ShortcutBinding?]) {
        defaults.set(try? JSONEncoder().encode(next), forKey: Self.preference)
        overrides = next
    }
}
