import SwiftUI

private struct StyleMeasure: View {
    let label: String
    let value: Double

    var body: some View {
        let amount = min(1, max(0, value))
        HStack(spacing: 8) {
            Text(label).font(.callout).frame(width: 76, alignment: .leading)
            ProgressView(value: amount).controlSize(.small)
            Text(amount.formatted(.percent.precision(.fractionLength(0))))
                .monospacedDigit().font(.caption).foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(amount.formatted(.percent.precision(.fractionLength(0))))
    }
}

struct MatchExplanation: View {
    let signals: ImageMatchSignals
    @State private var open = false

    private var label: String {
        if !signals.conflictingTraits.isEmpty { return "Conflict" }
        if let trait = signals.sharedTraits.first { return trait.capitalized }
        if (signals.context ?? 0) > 0.45 { return "Style" }
        if signals.composition >= max(signals.texture, signals.palette) { return "Layout" }
        return signals.palette >= signals.texture ? "Color" : "Texture"
    }

    var body: some View {
        Button { open.toggle() } label: {
            ViewThatFits {
                HStack(spacing: 4) {
                    Text(label).fixedSize()
                    Image(systemName: signals.conflictingTraits.isEmpty ? "info.circle" : "exclamationmark.circle")
                        .imageScale(.small)
                }
                Image(systemName: "info.circle")
            }
            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            .frame(minHeight: 24).contentShape(Rectangle())
        }
        .buttonStyle(LibraryPressStyle())
        .accessibilityLabel("Why this match").accessibilityValue(label).help("Why this match")
        .popover(isPresented: $open) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Why this match").font(.headline)
                Text("Visual similarity averaged across your references.").foregroundStyle(.secondary)
                StyleMeasure(label: "Color", value: signals.palette)
                StyleMeasure(label: "Layout", value: signals.composition)
                StyleMeasure(label: "Texture", value: signals.texture)
                if let similarity = signals.embedding {
                    StyleMeasure(label: "Image model", value: similarity)
                }
                if !signals.sharedTraits.isEmpty || !signals.conflictingTraits.isEmpty {
                    Divider()
                    if !signals.sharedTraits.isEmpty {
                        Label("Shared traits include \(signals.sharedTraits.formatted(.list(type: .and))).",
                              systemImage: "checkmark.circle")
                    }
                    if !signals.conflictingTraits.isEmpty {
                        Label("Your notes flag \(signals.conflictingTraits.formatted(.list(type: .and))) to avoid.",
                              systemImage: "minus.circle")
                    }
                } else if let score = signals.context, abs(score) > 0.01 {
                    Divider()
                    Label(score > 0 ? "Related notes, tags or descriptions" : "Conflicts with a reference note",
                          systemImage: score > 0 ? "checkmark.circle" : "minus.circle")
                }
                if let rating = signals.preference {
                    Label(rating > 0 ? "You liked this image" : "You disliked this image",
                          systemImage: rating > 0 ? "hand.thumbsup" : "hand.thumbsdown")
                }
            }
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16).frame(width: 260)
        }
    }
}

struct CaptureStyleInspector: View {
    let item: Capture
    let vault: URL
    @State private var style: ImageAppearance?
    @State private var expanded = false

    var body: some View {
        let description = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        VStack(alignment: .leading, spacing: 8) {
            if !description.isEmpty {
                Text(description).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let style {
                DisclosureGroup(isExpanded: $expanded) {
                    VStack(alignment: .leading, spacing: 9) {
                        StyleMeasure(label: "Brightness", value: style.brightness)
                        StyleMeasure(label: "Chroma", value: style.chroma)
                        StyleMeasure(label: "Detail", value: style.detail)
                    }
                    .padding(.top, 6)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Visual style").font(.callout.weight(.semibold))
                        Text(style.labels.joined(separator: " · ").capitalized)
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .help("Brightness, color intensity and the share of the image with fine detail")
            }
        }
        .task(id: item.file) {
            style = nil
            guard item.kind == "image", let file = item.file else { return }
            let id = item.id
            let result = await Task.detached(priority: .utility) { [vault] in
                Self.measure(id: id, file: URL(fileURLWithPath: file), vault: vault)
            }.value
            if !Task.isCancelled { style = result }
        }
    }

    nonisolated static func measure(id: String, file: URL, vault: URL, root: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/SearchFeatures")) -> ImageAppearance? {
        let files = vault.resolvingSymlinksInPath().appendingPathComponent("files", isDirectory: true)
        guard file.isFileURL, file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == files.path else { return nil }
        let directory = open(files.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard directory >= 0 else { return nil }
        defer { close(directory) }
        let cache = SearchFeatureCache(vault: vault, namespace: "image-v1-agent-\(ImageSimilarityMode.composition.cacheSuffix)", root: root)
        return try? ImageComparisonFeature.managed(id: id, name: file.lastPathComponent,
                                                   directory: directory, cache: cache, mode: .composition).appearance
    }
}
