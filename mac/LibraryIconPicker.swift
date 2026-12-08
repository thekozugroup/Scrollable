import SwiftUI

struct NewLibrarySpaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var name: String
    @Binding var color: String
    @Binding var icon: String?
    let create: (String, String?, String?) -> Void

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 14) {
            Text("New Space").font(.headline)
            TextField("Name", text: $name)
            TextField("Color (optional)", text: $color)
            LibraryIconPicker(selection: $icon, defaultIcon: "folder.fill")
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create Space") { create(trimmed, color.isEmpty ? nil : color, icon) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(16)
        .frame(width: 340)
    }
}

struct LibraryIconSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let defaultIcon: String
    @Binding var selection: String?
    @State private var draft: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            LibraryIconPicker(selection: $draft, defaultIcon: defaultIcon)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save Icon") {
                    selection = draft
                    dismiss()
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 340)
        .onAppear { draft = selection }
    }
}

struct LibraryIconPicker: View {
    @Binding var selection: String?
    let defaultIcon: String

    private let icons = [
        "folder", "books.vertical", "archivebox", "tray.full", "square.grid.2x2", "sparkles",
        "bookmark", "star", "heart", "flag", "pin", "lightbulb",
        "paintpalette", "paintbrush", "pencil.and.outline", "scribble", "textformat", "camera",
        "photo.on.rectangle", "film", "waveform", "music.note", "doc.text", "link",
        "globe", "mountain.2", "leaf", "sun.max", "moon.stars", "building.2",
        "desktopcomputer", "iphone", "terminal", "hammer", "shippingbox", "cube"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { selection = nil } label: { Label("Default Icon", systemImage: defaultIcon) }
                .accessibilityAddTraits(selection == nil ? .isSelected : [])
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6), spacing: 3) {
                ForEach(icons, id: \.self) { icon in
                    let label = icon.replacingOccurrences(of: ".", with: " ").capitalized
                    Button {
                        selection = icon
                    } label: {
                        Image(systemName: icon)
                            .font(.system(size: 16))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(selection == icon ? Color.accentColor.opacity(0.18) : .clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(selection == icon ? .isSelected : [])
                    .help(label)
                }
            }
        }
    }
}
