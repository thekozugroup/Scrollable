import SwiftUI

struct AudioTranscript: View {
    let item: Capture
    @ObservedObject var model: LibraryModel
    @State private var savedBody: String?

    var body: some View {
        let text = savedBody ?? item.body
        Group {
            if !text.isEmpty || item.kind.lowercased() == "voicenote" {
                ScrollView {
                    Text(text.isEmpty ? "No transcript was saved." : text)
                        .foregroundStyle(text.isEmpty ? .secondary : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(8)
            }
        }
        .task(id: item.body) {
            savedBody = nil
            let vault = model.vault
            if let data = try? await VaultRPC.call("read", ["id": item.id], vault: vault),
               let capture = try? JSONDecoder().decode(Capture.self, from: data),
               !Task.isCancelled, vault == model.vault {
                savedBody = capture.body
            }
        }
    }
}
