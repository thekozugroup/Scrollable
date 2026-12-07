import SwiftUI

struct ReleaseNotesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var release: UpdateRelease?
    @State private var error: String?
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("What's new").font(.headline)
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 46)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let release {
                        if let date = release.publishedAt {
                            Text(date, format: .dateTime.month(.wide).day().year()).foregroundStyle(.secondary)
                        }
                        Text(release.title ?? "Scrollable \(release.version)").font(.title2.weight(.semibold))
                        if let body = release.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(verbatim: body).textSelection(.enabled)
                        }
                    } else if let error {
                        Text(error).foregroundStyle(.secondary)
                        Button("Try again") { attempt += 1 }
                    } else {
                        ProgressView("Loading release notes…")
                    }
                    Button("Open full changelog") { openURL(UpdateClient.releases) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(28)
            }
        }
        .frame(width: 520, height: 548)
        .task(id: attempt) {
            error = nil
            do {
                guard let installed = UpdateVersion.installed() else { throw UpdateFailure.version }
                release = try await UpdateClient().latest(installed: installed)
                try Task.checkCancellation()
                if release == nil { error = "No release notes are available." }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
