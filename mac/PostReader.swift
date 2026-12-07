import AppKit
import SwiftUI

struct PostReader<Media: View>: View {
    let capture: Capture
    let vault: URL
    let media: (PostAttachment) -> Media

    @State private var attachments: [PostAttachment]?
    @State private var index = 0
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !capture.body.isEmpty {
                Text(capture.body).font(.callout).lineLimit(3).textSelection(.enabled)
            }
            if let attachments {
                if attachments.indices.contains(index) {
                    let attachment = attachments[index]
                    HStack {
                        Button("Previous Attachment", systemImage: "chevron.left") { index -= 1 }
                            .disabled(index == 0)
                        Menu {
                            ForEach(attachments.indices, id: \.self) { position in
                                Button("\(position + 1). \(name(attachments[position]))") { index = position }
                            }
                        } label: {
                            Text("\(index + 1) of \(attachments.count) · \(name(attachment))").lineLimit(1)
                        }
                        Button("Next Attachment", systemImage: "chevron.right") { index += 1 }
                            .disabled(index + 1 == attachments.count)
                    }
                    .labelStyle(.iconOnly)
                    media(attachment).id(index)
                } else {
                    Text("This post has no attachments.").foregroundStyle(.secondary)
                }
            } else if let error {
                Text(error).foregroundStyle(.secondary)
            } else {
                ProgressView("Loading attachments…")
            }
        }
        .task {
            do {
                attachments = try await Self.load(id: capture.id, vault: vault)
            } catch is CancellationError {
            } catch {
                self.error = "Could not load this post. \(error.localizedDescription)"
            }
        }
    }

    static func load(id: String, vault: URL) async throws -> [PostAttachment] {
        let data = try await VaultRPC.call("read", ["id": id], vault: vault)
        try Task.checkCancellation()
        let post = try JSONDecoder().decode(Post.self, from: data)
        if let attachments = post.attachments { return attachments.filter(\.isOriginal) }
        if let file = post.file, file.hasPrefix("/") {
            return [PostAttachment(path: file, kind: ContentExtraction.attachmentKind(for: URL(fileURLWithPath: file)))]
        }
        return []
    }

    private struct Post: Decodable {
        let attachments: [PostAttachment]?
        let file: String?
    }

    private func name(_ attachment: PostAttachment) -> String {
        attachment.original_filename ?? attachment.fileURL?.lastPathComponent ?? "Attachment"
    }
}
