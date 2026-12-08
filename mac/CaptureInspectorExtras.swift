import ImageIO
import SwiftUI

struct CaptureInspectorPalette: View {
    let path: String
    let version: Int?
    @State private var colors: [String] = []

    var body: some View {
        HStack(spacing: 4) {
            ForEach(colors, id: \.self) { hex in
                if let swatch = CaptureSwatch(hex: "#\(hex)") {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(swatch.hex, forType: .string)
                    } label: {
                        Circle().fill(swatch.color)
                            .overlay { Circle().strokeBorder(.primary.opacity(0.12)) }
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy color \(swatch.hex)")
                    .help("Copy \(swatch.hex)")
                }
            }
            if !colors.isEmpty {
                Button("Pick a screen color", systemImage: "eyedropper") {
                    NSColorSampler().show { color in
                        if let color, let hex = CaptureSwatch.hex(for: color) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(hex, forType: .string)
                        }
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .background(.primary.opacity(0.07), in: Circle())
                .help("Pick a screen color and copy its hex code")
            }
        }
        .task(id: [path, version.map(String.init) ?? ""]) {
            colors = []
            let url = URL(fileURLWithPath: path)
            let palette = await Task.detached(priority: .utility) {
                ReaderImageInsights.dominantColors(for: url)
            }.value
            if !Task.isCancelled { colors = palette }
        }
    }
}

struct CaptureInspectorRow: View {
    let title: String
    let value: String
    var badge = false

    init(_ title: String, value: String, badge: Bool = false) {
        self.title = title
        self.value = value
        self.badge = badge
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(.secondary).fixedSize()
            Spacer(minLength: 0)
            if badge {
                Text(value).font(.caption.weight(.medium))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.quaternary) }
            } else {
                Text(value).lineLimit(1).truncationMode(.middle)
            }
        }
        .padding(.vertical, 11)
        .help(value)
        .accessibilityElement(children: .combine)
    }
}

struct CaptureInspectorFileDetails: View {
    let path: String
    let filename: String?
    let showsDimensions: Bool
    let version: Int?
    @State private var dimensions: String?
    @State private var byteCount: Int?

    var body: some View {
        let url = URL(fileURLWithPath: path)
        Group {
            Divider()
            CaptureInspectorRow("File name", value: filename ?? url.lastPathComponent)
            if let dimensions {
                Divider()
                CaptureInspectorRow("Dimensions", value: dimensions)
            }
            if let byteCount {
                Divider()
                CaptureInspectorRow("Size", value: Int64(byteCount).formatted(.byteCount(style: .file)))
            }
            if !url.pathExtension.isEmpty {
                Divider()
                CaptureInspectorRow("Format", value: url.pathExtension.uppercased(), badge: true)
            }
        }
        .task(id: [path, version.map(String.init) ?? ""]) {
            dimensions = nil
            byteCount = nil
            let measureImage = showsDimensions
            let details = await Task.detached(priority: .utility) {
                let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard measureImage,
                      let image = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                      let width = properties[kCGImagePropertyPixelWidth] as? Int,
                      let height = properties[kCGImagePropertyPixelHeight] as? Int else {
                    return (bytes, nil as String?)
                }
                let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
                return (bytes, (5...8).contains(orientation) ? "\(height) × \(width)" : "\(width) × \(height)")
            }.value
            guard !Task.isCancelled else { return }
            (byteCount, dimensions) = details
        }
    }
}

struct CaptureInspectorComments: View {
    let item: Capture
    let vault: URL
    let revision: Int
    @State private var comments: [ReaderAnnotation] = []
    @State private var draft = ""
    @State private var posting = false
    @State private var loadError: String?
    @State private var postError: String?
    @State private var reload = 0

    private var message: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Comments").font(.caption.weight(.medium)).textCase(.uppercase)
                .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            Divider()
            ForEach(comments) { comment in
                Text(comment.text).font(.callout).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Divider()
            }
            if let loadError {
                Text(loadError).font(.caption).foregroundStyle(.secondary)
                Button("Reload Comments") { reload += 1 }
            }
            if let postError { Text(postError).font(.caption).foregroundStyle(.red) }
            if !item.trashed {
                HStack(spacing: 8) {
                    TextField("Add a comment…", text: $draft, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.plain)
                        .onSubmit(post)
                    Button("Post Comment", systemImage: "arrow.up.circle.fill", action: post)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .font(.title3)
                        .foregroundStyle(message.isEmpty ? Color.secondary : Color.accentColor)
                        .disabled(message.isEmpty)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .disabled(posting)
            }
        }
        .task(id: [revision, reload]) {
            do {
                let data = try await VaultRPC.call("annotations", ["id": item.id], vault: vault)
                try Task.checkCancellation()
                comments = try JSONDecoder().decode([ReaderAnnotation].self, from: data).filter { $0.kind == "comment" }
                loadError = nil
            } catch {
                if !Task.isCancelled { loadError = error.localizedDescription }
            }
        }
    }

    private func post() {
        let text = message
        guard !posting, !item.trashed, !text.isEmpty else { return }
        posting = true
        postError = nil
        Task {
            defer { posting = false }
            do {
                _ = try await VaultRPC.call("add_annotation", ["id": item.id, "kind": "comment", "text": text], vault: vault)
                draft = ""
                reload += 1
            } catch {
                postError = error.localizedDescription
            }
        }
    }
}
