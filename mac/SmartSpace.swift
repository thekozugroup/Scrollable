import Foundation
import SwiftUI

enum CaptureStatusFilter: String {
    case pinned, untagged, unenriched, unopened
    case note = "has_note", comments = "has_comments", reminder = "has_reminder"

    static let statusChoices: [Self] = [.pinned, .untagged, .unenriched, .unopened]
    static let hasChoices: [Self] = [.note, .comments, .reminder]

    var icon: String {
        switch self {
        case .pinned: "pin"
        case .untagged: "number"
        case .unenriched: "sparkles"
        case .unopened: "eye.slash"
        case .note: "note.text"
        case .comments: "bubble.left"
        case .reminder: "bell"
        }
    }

    var chipTitle: String {
        switch self {
        case .note: "Note"
        case .comments: "Comments"
        case .reminder: "Reminder"
        default: title
        }
    }

    var title: String {
        switch self {
        case .pinned: "Pinned"
        case .untagged: "Untagged"
        case .unenriched: "Not enriched"
        case .unopened: "Unopened"
        case .note: "Has a note"
        case .comments: "Has comments"
        case .reminder: "Has a reminder"
        }
    }
}

private struct SmartSpaceSourceControl: View {
    @Binding var source: String?
    let vault: URL
    let scope: String?
    @State private var choosing = false

    var body: some View {
        LabeledContent("Source") {
            Button(source.map(LibraryCaptureSources.title) ?? "Any") { choosing = true }
                .popover(isPresented: $choosing) {
                    LibraryCaptureSources(vault: vault, filters: ["scope": scope ?? "all"], choose: {
                        source = $0
                        choosing = false
                    }, dismiss: { choosing = false })
                }
            if source != nil {
                Button("Clear Source", systemImage: "xmark.circle") { source = nil }
                    .labelStyle(.iconOnly)
            }
        }
    }
}

struct SmartSpace: Decodable, Identifiable {
    let id: String
    let name: String
    let filters: Filters
    let sidebar_color: String?

    struct Filters: Codable, Equatable {
        var scope: String?
        var query: String?
        var meaning: String?
        var text_criteria: [String]?
        var like_this: String?
        var like_this_mode: String?
        var like_this_references: [String]?
        var like_this_exclude_space: String?
        var like_this_limit: Int?
        var color: String?
        var named_color: String?
        var kind: String?
        var kinds: [String]?
        var space: String?
        var spaces: [String]?
        var tag: String?
        var tags: [String]?
        var author: String?
        var area: String?
        var preference: String?
        var source: String?
        var pinned: Bool?
        var untagged: Bool?
        var unenriched: Bool?
        var unopened: Bool?
        var has_note: Bool?
        var has_comments: Bool?
        var has_reminder: Bool?
        var has_reader: Bool?
        var created_days: Int?
        var created_today: Bool?
        var created_since: Int?
        var created_before: Int?
        var created_period: LibraryDatePeriod?
        var sort: String?
        var seed: Int?

        var relatedCaptureFilter: LibraryModel.RelatedCaptureFilter? {
            like_this.map {
                .init(id: $0, mode: like_this_mode == "composition" ? .composition : .visual,
                      referenceIDs: like_this_references ?? [], excludedSpace: like_this_exclude_space,
                      imageLimit: like_this_limit ?? 5)
            }
        }

        var activeKinds: [String] {
            get { kinds ?? kind.map { [$0] } ?? [] }
            set {
                kind = newValue.count == 1 ? newValue.first : nil
                kinds = newValue.count > 1 ? newValue : nil
            }
        }

        var activeTags: [String] {
            get { tags ?? tag.map { [$0] } ?? [] }
            set {
                tag = newValue.count == 1 ? newValue.first : nil
                tags = newValue.count > 1 ? newValue : nil
            }
        }

        var normalized: Self {
            var result = self
            result.activeKinds = Array(Set(activeKinds)).sorted()
            if let spaces { result.spaces = spaces.isEmpty ? nil : Array(Set(spaces)).sorted() }
            result.activeTags = activeTags.sorted()
            result.color = result.color.flatMap { CaptureSwatch(hex: $0)?.hex }
            if result.like_this == nil {
                result.like_this_mode = nil
                result.like_this_references = nil
                result.like_this_exclude_space = nil
                result.like_this_limit = nil
            }
            if result.like_this_references?.isEmpty == true { result.like_this_references = nil }
            if result.like_this_limit == 5 { result.like_this_limit = nil }
            if result.scope == "all" { result.scope = nil }
            if let query = result.query, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { result.query = nil }
            if let query = result.query, result.text_criteria == [query] { result.text_criteria = nil }
            if result.pinned == false { result.pinned = nil }
            if result.untagged == false { result.untagged = nil }
            if result.unenriched == false { result.unenriched = nil }
            if result.unopened == false { result.unopened = nil }
            if result.has_note == false { result.has_note = nil }
            if result.has_comments == false { result.has_comments = nil }
            if result.has_reminder == false { result.has_reminder = nil }
            if result.created_since == nil || result.created_before == nil { result.created_period = nil }
            if result.created_today == false { result.created_today = nil }
            return result
        }
    }
}

struct SmartSpaceEditor: View {
    struct Draft: Identifiable {
        let id = UUID()
        let viewID: String?
        var name: String
        var filters: SmartSpace.Filters
        var sidebarColor: String? = nil
    }

    @State var draft: Draft
    @ObservedObject var model: LibraryModel
    var nameOnly = false
    let onSave: (SmartSpace) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.viewID == nil ? "Save as Smart Space" : "Edit Smart Space").font(.headline)
            Form {
                TextField("Name", text: $draft.name)
                    .focused($nameFocused)
                    .onSubmit { if canSave { save() } }
                if !nameOnly {
                    sidebarAppearance
                    criteria
                }
            }
            if let failure { Text(failure).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: nameOnly ? 300 : 420)
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .onAppear { nameFocused = true }
    }

    private var canSave: Bool {
        !busy && !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (draft.filters.color == nil || draft.filters.normalized.color != nil)
    }

    private var sidebarAppearance: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Sidebar color", systemImage: "line.3.horizontal.decrease.circle")
                .foregroundStyle(draft.sidebarColor.flatMap { CaptureSwatch(hex: $0)?.color } ?? .secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(25), spacing: 6), count: 10), spacing: 7) {
                ForEach(Self.sidebarPalette, id: \.0) { label, hex in
                    Button {
                        draft.sidebarColor = hex
                    } label: {
                        Circle()
                            .fill(CaptureSwatch(hex: hex)?.color ?? .secondary)
                            .overlay {
                                if draft.sidebarColor == hex {
                                    Image(systemName: "checkmark").font(.caption2.bold()).foregroundStyle(.white)
                                }
                            }
                            .frame(width: 18, height: 18)
                            .frame(width: 25, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(draft.sidebarColor == hex ? .isSelected : [])
                }
            }
            Button("Use Default Color") { draft.sidebarColor = nil }
                .disabled(draft.sidebarColor == nil)
        }
    }

    private static let sidebarPalette: [(String, String)] = [
        ("Scarlet", "#BE3C4E"), ("Coral", "#D46557"), ("Tangerine", "#C76B23"),
        ("Marigold", "#AA790D"), ("Olive", "#858718"), ("Fern", "#54843E"),
        ("Jade", "#15835F"), ("Teal", "#128786"), ("Sky", "#2081AE"),
        ("Cobalt", "#3E6BC5"), ("Indigo", "#585EB8"), ("Slate", "#536778"),
        ("Iris", "#7862BA"), ("Plum", "#964EA7"), ("Magenta", "#AD4184"),
        ("Rose", "#BD5075"), ("Sand", "#AB8057"), ("Copper", "#9D6049"),
        ("Wine", "#914360"), ("Graphite", "#5A5D65"),
    ]

    private var criteria: some View {
        Group {
            if draft.filters.like_this != nil {
                Button("Remove Like This Filter") {
                    draft.filters.like_this = nil
                    draft.filters.like_this_mode = nil
                }
            }
            if draft.filters.meaning != nil {
                Button("Remove Meaning Filter") { draft.filters.meaning = nil }
            }
            if let name = draft.filters.named_color {
                Button("Remove Color Filter \(name.capitalized)") { draft.filters.named_color = nil }
            }
            TextField("Search", text: Binding(get: { draft.filters.query ?? "" }, set: {
                draft.filters.query = $0.isEmpty ? nil : $0
                draft.filters.text_criteria = nil
            }))
            TextField("Color", text: Binding(
                get: { draft.filters.color ?? "" },
                set: { draft.filters.color = $0.isEmpty ? nil : $0 }
            ), prompt: Text("#RRGGBB"))
            Picker("Library view", selection: Binding(get: { draft.filters.scope ?? "all" }, set: { draft.filters.scope = $0 })) {
                let legacyScope = draft.filters.scope.flatMap {
                    ["inbox", "later", "archive"].contains($0) ? [($0, "Existing status filter")] : nil
                } ?? []
                ForEach([("all", "Library"), ("favorites", "Starred"), ("trash", "Trash")] + legacyScope, id: \.0) { value, label in
                    Text(label).tag(value)
                }
            }
            Menu(draft.filters.activeKinds.isEmpty ? "Type" : "Type (\(draft.filters.activeKinds.count))") {
                ForEach(LibraryCaptureTypes.entries(additional: model.items.map(\.kind) + draft.filters.activeKinds)) { entry in
                    Toggle(entry.title, isOn: Binding(get: {
                        draft.filters.activeKinds.contains(entry.id)
                    }, set: { enabled in
                        if enabled { draft.filters.activeKinds.append(entry.id) }
                        else { draft.filters.activeKinds.removeAll { $0 == entry.id } }
                    }))
                }
            }
            if let space = draft.filters.space {
                Button("Remove required Space \(model.spaceLabel(space))") { draft.filters.space = nil }
            }
            let selectedSpaces = draft.filters.spaces ?? []
            Menu(selectedSpaces.isEmpty ? "Space" : "Space (\(selectedSpaces.count))") {
                ForEach(model.spaceRows, id: \.selector) { row in
                    Toggle(model.spaceMenuLabel(row), isOn: Binding(get: {
                        draft.filters.spaces?.contains(row.selector) == true
                    }, set: { enabled in
                        var spaces = draft.filters.spaces ?? []
                        if enabled { spaces.append(row.selector) }
                        else { spaces.removeAll { $0 == row.selector } }
                        draft.filters.spaces = spaces.isEmpty ? nil : spaces
                    }))
                }
            }
            filterPicker("Area", selection: $draft.filters.area) {
                ForEach(model.areas, id: \.self) { Text($0).tag(Optional($0)) }
            }
            Menu(draft.filters.activeTags.isEmpty ? "Tags" : "Tags (\(draft.filters.activeTags.count))") {
                ForEach(model.tags, id: \.self) { name in
                    Toggle(name, isOn: Binding {
                        draft.filters.activeTags.contains(name)
                    } set: { enabled in
                        if enabled { draft.filters.activeTags.append(name) }
                        else { draft.filters.activeTags.removeAll { $0 == name } }
                    })
                }
            }
            AuthorFilterControl(author: $draft.filters.author, vault: model.vault)
                .id(model.vault)
            filterPicker("Preference", selection: $draft.filters.preference) {
                ForEach(["like", "dislike", "neutral"], id: \.self) { Text($0.capitalized).tag(Optional($0)) }
            }
            SmartSpaceSourceControl(source: $draft.filters.source, vault: model.vault, scope: draft.filters.scope)
            Picker("Saved", selection: dateChoice) {
                Text("Any Date").tag(nil as Int?)
                Text("Today").tag(Optional(0))
                ForEach([7, 30, 365], id: \.self) { Text("Last \($0) Days").tag(Optional($0)) }
                if draft.filters.created_since != nil || draft.filters.created_before != nil {
                    Text("Custom Range").tag(Optional(-1))
                }
            }
            Toggle("Pinned Only", isOn: Binding(get: { draft.filters.pinned == true }, set: { draft.filters.pinned = $0 ? true : nil }))
            Toggle("Untagged", isOn: flag(\.untagged))
            Toggle("Not enriched", isOn: flag(\.unenriched))
            Toggle("Unopened", isOn: flag(\.unopened))
            Toggle("Has Note", isOn: flag(\.has_note))
            Toggle("Has Comments", isOn: flag(\.has_comments))
            Toggle("Has Reminder", isOn: flag(\.has_reminder))
        }
    }

    private var dateChoice: Binding<Int?> {
        Binding {
            if draft.filters.created_since != nil || draft.filters.created_before != nil { return -1 }
            if draft.filters.created_today == true { return 0 }
            return draft.filters.created_days
        } set: { value in
            guard value != -1 else { return }
            draft.filters.created_since = nil
            draft.filters.created_before = nil
            draft.filters.created_period = nil
            draft.filters.created_today = value == 0 ? true : nil
            draft.filters.created_days = value == 0 ? nil : value
        }
    }

    private func flag(_ key: WritableKeyPath<SmartSpace.Filters, Bool?>) -> Binding<Bool> {
        Binding(get: { draft.filters[keyPath: key] == true }, set: { draft.filters[keyPath: key] = $0 ? true : nil })
    }

    private func filterPicker<Options: View>(_ label: String, selection: Binding<String?>, @ViewBuilder options: () -> Options) -> some View {
        Picker(label, selection: selection) {
            Text("Any").tag(nil as String?)
            options()
        }
    }

    private func save() {
        busy = true
        failure = nil
        Task {
            defer { busy = false }
            do {
                if let view = try await model.saveSmartSpace(draft.viewID, name: draft.name,
                    filters: draft.filters.normalized, sidebarColor: draft.sidebarColor, saveColor: !nameOnly) {
                    onSave(view)
                }
                dismiss()
            } catch { failure = error.localizedDescription }
        }
    }
}
