import Foundation
import SwiftUI

enum CaptureStatusFilter: String {
    case pinned, untagged, unopened
    case note = "has_note", comments = "has_comments", reminder = "has_reminder"

    var title: String {
        switch self {
        case .pinned: "Pinned"
        case .untagged: "Untagged"
        case .unopened: "Unopened"
        case .note: "Note"
        case .comments: "Comments"
        case .reminder: "Reminder"
        }
    }
}

struct CaptureDateRange: Equatable {
    var start: Int?
    var end: Int?
}

struct SmartSpace: Decodable, Identifiable {
    let id: String
    let name: String
    let filters: Filters

    struct Filters: Codable, Equatable {
        var scope: String?
        var query: String?
        var text_criteria: [String]?
        var like_this: String?
        var like_this_mode: String?
        var color: String?
        var named_color: String?
        var kind: String?
        var space: String?
        var tag: String?
        var area: String?
        var preference: String?
        var source: String?
        var pinned: Bool?
        var untagged: Bool?
        var unopened: Bool?
        var has_note: Bool?
        var has_comments: Bool?
        var has_reminder: Bool?
        var created_days: Int?
        var created_today: Bool?
        var created_since: Int?
        var created_before: Int?

        var relatedCaptureFilter: LibraryModel.RelatedCaptureFilter? {
            like_this.map { .init(id: $0, mode: like_this_mode == "composition" ? .composition : .visual) }
        }

        var normalized: Self {
            var result = self
            result.color = result.color.flatMap { CaptureSwatch(hex: $0)?.hex }
            if result.like_this == nil { result.like_this_mode = nil }
            if result.scope == "all" { result.scope = nil }
            if let query = result.query, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { result.query = nil }
            if result.pinned == false { result.pinned = nil }
            if result.untagged == false { result.untagged = nil }
            if result.unopened == false { result.unopened = nil }
            if result.has_note == false { result.has_note = nil }
            if result.has_comments == false { result.has_comments = nil }
            if result.has_reminder == false { result.has_reminder = nil }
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
                if !nameOnly { criteria }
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

    private var criteria: some View {
        Group {
            if draft.filters.like_this != nil {
                Button("Remove Like This Filter") {
                    draft.filters.like_this = nil
                    draft.filters.like_this_mode = nil
                }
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
                ForEach([("all", "Library"), ("inbox", "Inbox"), ("later", "Later"), ("archive", "Archive"), ("favorites", "Starred"), ("trash", "Trash")], id: \.0) { value, label in
                    Text(label).tag(value)
                }
            }
            filterPicker("Kind", selection: $draft.filters.kind) {
                ForEach(Set(["note", "quote", "link", "image", "pdf", "audio", "video", "file", "markdown", "code", "text", "color"] + model.items.map(\.kind)).sorted(), id: \.self) { value in
                    Text(value.capitalized).tag(Optional(value))
                }
            }
            filterPicker("Space", selection: $draft.filters.space) {
                ForEach(model.spaceRows, id: \.selector) { row in
                    Text(model.spaceMenuLabel(row)).tag(Optional(row.selector))
                }
            }
            filterPicker("Area", selection: $draft.filters.area) {
                ForEach(model.areas, id: \.self) { Text($0).tag(Optional($0)) }
            }
            filterPicker("Tag", selection: $draft.filters.tag) {
                ForEach(model.tags, id: \.self) { Text($0).tag(Optional($0)) }
            }
            filterPicker("Preference", selection: $draft.filters.preference) {
                ForEach(["like", "dislike", "neutral"], id: \.self) { Text($0.capitalized).tag(Optional($0)) }
            }
            filterPicker("Source", selection: $draft.filters.source) {
                Text("YouTube").tag(Optional("youtube"))
            }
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
                if let view = try await model.saveSmartSpace(draft.viewID, name: draft.name, filters: draft.filters.normalized) {
                    onSave(view)
                }
                dismiss()
            } catch { failure = error.localizedDescription }
        }
    }
}
