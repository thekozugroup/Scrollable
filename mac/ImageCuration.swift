import SwiftUI

struct ImageCuration {
    struct Image: Identifiable, Equatable {
        let id: String
        let title: String
        let file: URL

        var name: String { title.isEmpty ? "Untitled image" : title }
        var anchor: VaultImageSearch.Anchor { .init(id: id, file: file) }
    }

    private(set) var references: [Image]
    private(set) var picks: [Image] = []

    init(references: [Image] = []) {
        self.references = references
    }

    mutating func addReference(_ image: Image) {
        guard !references.contains(where: { $0.id == image.id }) else { return }
        references.append(image)
    }

    mutating func removeReference(_ id: String) {
        references.removeAll { $0.id == id }
    }

    mutating func togglePick(_ image: Image) {
        if picks.contains(where: { $0.id == image.id }) {
            picks.removeAll { $0.id == image.id }
        } else {
            picks.append(image)
        }
    }
}

struct ImageCurationTray: View {
    let anchor: ImageCuration.Image
    @Binding var curation: ImageCuration
    @ObservedObject var model: LibraryModel
    var showSingleReference = false
    @State private var showingReferences = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showSingleReference || !curation.references.isEmpty {
                let references = [anchor] + curation.references
                Button {
                    showingReferences.toggle()
                } label: {
                    HStack(spacing: 7) {
                        HStack(spacing: -16) {
                            ForEach(Array(references.prefix(6))) { image in
                                CaptureThumbnail(path: image.file.path, version: nil)
                                    .frame(width: 38, height: 38)
                                    .background(.background)
                                    .clipShape(.rect(cornerRadius: 7))
                                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.background, lineWidth: 2) }
                            }
                        }
                        Text(references.count.formatted())
                            .monospacedDigit()
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("Search references")
                .accessibilityValue(references.count.formatted())
                .help("Manage search references")
                .popover(isPresented: $showingReferences, arrowEdge: .bottom) {
                    ViewThatFits(in: .vertical) {
                        referenceList.fixedSize(horizontal: false, vertical: true)
                        ScrollView { referenceList }
                    }
                    .frame(width: 225)
                    .frame(maxHeight: 250)
                }
            }
            let images = [anchor] + curation.references + curation.picks
            if images.count > 1 {
                let ids = Self.uniqueIDs(images)
                ImageSpaceMenu(title: "Add Collection (\(ids.count)) to Space", ids: ids, model: model)
            }
        }
        .controlSize(.small)
    }

    private static func uniqueIDs(_ images: [ImageCuration.Image]) -> [String] {
        var seen = Set<String>()
        return images.compactMap { seen.insert($0.id).inserted ? $0.id : nil }
    }

    private var referenceList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(anchor.name, systemImage: "photo")
                .lineLimit(1)
                .accessibilityHint("Primary reference")
            ForEach(curation.references) { image in
                HStack {
                    Text(image.name).lineLimit(1)
                    Spacer()
                    Button("Remove \(image.name)", systemImage: "minus.circle") {
                        curation.removeReference(image.id)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(12)
    }
}

struct ImageCurationMenu: View {
    let image: ImageCuration.Image
    @Binding var curation: ImageCuration
    @ObservedObject var model: LibraryModel

    var body: some View {
        Menu {
            Button("Use as Search Reference", systemImage: "plus.magnifyingglass") {
                curation.addReference(image)
            }
            let picked = curation.picks.contains { $0.id == image.id }
            Button(picked ? "Remove from Collection" : "Keep in Collection",
                   systemImage: picked ? "minus.circle" : "checkmark.circle") {
                curation.togglePick(image)
            }
            ImageSpaceMenu(title: "Add Image to Space", ids: [image.id], model: model)
        } label: {
            Label("Actions for \(image.name)", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct ImageSpaceMenu: View {
    let title: String
    let ids: [String]
    @ObservedObject var model: LibraryModel
    @State private var saving = false
    @State private var filed: String?

    var body: some View {
        Menu(filed ?? title) {
            if let current = model.space, model.spaceRows.contains(where: { $0.selector == current }) {
                Button("Current Space · \(model.spaceLabel(current))") { add(to: current) }
                Divider()
            }
            ForEach(model.spaceRows.filter { $0.selector != model.space }, id: \.selector) { space in
                Button(model.spaceMenuLabel(space)) { add(to: space.selector) }
            }
        }
        .disabled(saving || ids.isEmpty || model.spaceRows.isEmpty)
        .onChange(of: ids) { _, _ in filed = nil }
        .onChange(of: model.spaceDragLibrary) { _, _ in filed = nil }
    }

    private func add(to space: String) {
        let library = model.spaceDragLibrary
        let name = model.spaceLabel(space)
        let vault = model.vault
        let selection = ids
        saving = true
        Task {
            defer { saving = false }
            do {
                _ = try await VaultRPC.call("bulk_organize",
                    ["action": "add_spaces", "ids": selection, "spaces": [space]], vault: vault)
                guard model.spaceDragLibrary == library else { return }
                if ids == selection { filed = "Added to \(name)" }
                model.refresh()
            } catch {
                if model.spaceDragLibrary == library { model.error = error.localizedDescription }
            }
        }
    }
}
