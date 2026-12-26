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
    var hiddenSpace: String?
    var useBuiltIn = false

    mutating func discard(_ ids: Set<String>) {
        references.removeAll { ids.contains($0.id) }
        picks.removeAll { ids.contains($0.id) }
    }

    init(references: [Image] = []) {
        self.references = references
    }

    mutating func addReference(_ image: Image) {
        guard !references.contains(where: { $0.id == image.id }) else { return }
        picks.removeAll { $0.id == image.id }
        references.append(image)
    }

    mutating func removeReference(_ id: String) {
        references.removeAll { $0.id == id }
    }

    mutating func clearPicks() { picks.removeAll() }

    mutating func togglePick(_ image: Image) {
        guard !references.contains(where: { $0.id == image.id }) else { return }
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
    var expand: (() -> Void)?
    @State private var showingReferences = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showSingleReference || !curation.references.isEmpty || !curation.picks.isEmpty {
                let references = [anchor] + curation.references
                HStack(spacing: 6) {
                    Button {
                        showingReferences.toggle()
                    } label: {
                        HStack(spacing: 7) {
                            HStack(spacing: -16) {
                                ForEach(Array(references.prefix(3))) { image in
                                    CaptureThumbnail(path: image.file.path, version: nil)
                                        .frame(width: 38, height: 38)
                                        .background(.background)
                                        .clipShape(.rect(cornerRadius: 7))
                                        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.background, lineWidth: 2) }
                                }
                            }
                            ViewThatFits(in: .horizontal) {
                                Text(references.count == 1 ? "1 reference" : "\(references.count) references").fixedSize()
                                Text(references.count.formatted()).monospacedDigit()
                            }
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
                    if let expand {
                        Spacer(minLength: 0)
                        Button("Expand Results", systemImage: "arrow.up.left.and.arrow.down.right", action: expand)
                            .labelStyle(.iconOnly).buttonStyle(FrostedIconButtonStyle())
                            .help("Expand results")
                    }
                }
            }
            let images = [anchor] + curation.references + curation.picks
            if images.count > 1 {
                let ids = Self.uniqueIDs(images)
                ImageCurationMenu(target: .collection(ids), model: model)
                    .id(ids)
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
            Text("Search references").font(.subheadline.weight(.semibold))
            imageRow(anchor, remove: nil)
            ForEach(curation.references) { image in
                imageRow(image) { curation.removeReference(image.id) }
            }
            if !curation.picks.isEmpty {
                Divider()
                HStack {
                    Text("Kept for collection").font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Clear") { curation.clearPicks() }.buttonStyle(.link)
                }
                ForEach(curation.picks) { image in
                    imageRow(image) { curation.togglePick(image) }
                }
            }
        }
        .padding(12)
    }

    private func imageRow(_ image: ImageCuration.Image, remove: (() -> Void)?) -> some View {
        HStack(spacing: 8) {
            CaptureThumbnail(path: image.file.path, version: nil)
                .frame(width: 30, height: 30).clipShape(.rect(cornerRadius: 6)).accessibilityHidden(true)
            Text(image.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if let remove {
                Button("Remove \(image.name)", systemImage: "minus.circle", action: remove)
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
            } else {
                Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityLabel("Primary reference")
            }
        }
    }
}

struct SpaceDestinations: View {
    @ObservedObject var model: LibraryModel
    let choose: (String) -> Void
    let create: () -> Void

    var body: some View {
        if let current = model.space, model.spaceRows.contains(where: { $0.selector == current }) {
            Button("Current Space · \(model.spaceLabel(current))") { choose(current) }
        }
        ForEach(model.spaceRows.filter { $0.selector != model.space }, id: \.selector) { space in
            Button(model.spaceMenuLabel(space)) { choose(space.selector) }
        }
        if !model.spaceRows.isEmpty { Divider() }
        Button("New Space…", systemImage: "folder.badge.plus", action: create)
    }
}

// A submenu is discarded as soon as it closes. Present from the control that owns the menu.
struct NewSpaceForCaptures: ViewModifier {
    @Binding var ids: [String]
    let add: ([String], String) -> Void
    @State private var name = ""

    func body(content: Content) -> some View {
        content.alert("Add to a New Space", isPresented: Binding(
            get: { !ids.isEmpty },
            set: { if !$0 { ids = [] } }
        ), presenting: ids) { selection in
            TextField("Space name", text: $name)
            Button("Cancel", role: .cancel) {}
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            Button("Create and Add") { add(selection, trimmed) }.disabled(trimmed.isEmpty)
        } message: { selection in
            Text(selection.count == 1 ? "Add 1 capture." : "Add \(selection.count) captures.")
        }
        .onChange(of: ids) { _, _ in name = "" }
    }
}

struct ImageCurationMenu: View {
    enum Target {
        case image(ImageCuration.Image, Binding<ImageCuration>)
        case collection([String])

        var ids: [String] {
            switch self {
            case .image(let image, _): [image.id]
            case .collection(let ids): ids
            }
        }
    }

    let target: Target
    @ObservedObject var model: LibraryModel
    var menuTitle: String? = nil
    @State private var saving = false
    @State private var filed: String?
    @State private var newSpaceIDs: [String] = []

    var body: some View {
        Group {
            switch target {
            case .image(let image, let curation):
                Menu {
                    if curation.wrappedValue.references.contains(where: { $0.id == image.id }) {
                        Button("Remove Search Reference", systemImage: "minus.magnifyingglass") {
                            curation.wrappedValue.removeReference(image.id)
                        }
                    } else {
                        Button("Use as Search Reference", systemImage: "plus.magnifyingglass") {
                            curation.wrappedValue.addReference(image)
                        }
                        let kept = curation.wrappedValue.picks.contains { $0.id == image.id }
                        Button(kept ? "Remove from Collection" : "Keep in Collection",
                               systemImage: kept ? "minus.circle" : "checkmark.circle") {
                            curation.wrappedValue.togglePick(image)
                        }
                    }
                    Menu("Add Image to Space") { destinations }
                } label: {
                    Label(filed ?? "Actions for \(image.name)", systemImage: filed == nil ? "ellipsis.circle" : "checkmark.circle.fill")
                        .labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            case .collection(let ids):
                Menu(filed ?? menuTitle ?? "Add Collection (\(ids.count)) to Space") { destinations }
            }
        }
        .modifier(NewSpaceForCaptures(ids: $newSpaceIDs) { ids, name in
            add(ids, to: name, create: true)
        })
        .disabled(saving || target.ids.isEmpty)
        .task(id: filed) {
            guard filed != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { filed = nil }
        }
        .onChange(of: target.ids) { _, _ in filed = nil; newSpaceIDs = [] }
        .onChange(of: model.spaceDragLibrary) { _, _ in filed = nil; newSpaceIDs = [] }
    }

    private var destinations: some View {
        SpaceDestinations(model: model, choose: { add(target.ids, to: $0) }, create: { newSpaceIDs = target.ids })
    }

    private func add(_ ids: [String], to space: String, create: Bool = false) {
        let library = model.spaceDragLibrary
        let name = model.spaceLabel(space)
        let vault = model.vault
        saving = true
        Task {
            do {
                let fields: [String: Any] = create ? ["action": "add_space", "ids": ids, "name": space]
                    : ["action": "add_spaces", "ids": ids, "spaces": [space]]
                _ = try await VaultRPC.call("bulk_organize", fields, vault: vault)
                saving = false
                guard model.spaceDragLibrary == library else { return }
                model.refresh()
                filed = "Added to \(name)"
            } catch {
                saving = false
                if model.spaceDragLibrary == library { model.error = error.localizedDescription }
            }
        }
    }
}
