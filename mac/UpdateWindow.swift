import AppKit
import CoreServices
import UniformTypeIdentifiers
import SwiftUI

@MainActor
struct UpdateSettings: View {
    let openUpdates: () -> Void
    @State private var message = "Check for updates"
    @State private var foundRelease = false
    @State private var checking = false

    var body: some View {
        LabeledContent {
            HStack {
                if foundRelease {
                    Button("View update", action: openUpdates)
                }
                Button("Check now") { checking = true }
                    .disabled(checking)
            }
        } label: {
            Text(message)
            if let version = UpdateVersion.installed() {
                Text("Version \(version.description)")
            }
        }
        .task(id: checking) {
            guard checking else { return }
            defer { checking = false }
            foundRelease = false
            message = "Checking for updates…"
            do {
                guard let installed = UpdateVersion.installed() else { throw UpdateFailure.version }
                let release = try await UpdateClient().check(installed: installed)
                try Task.checkCancellation()
                foundRelease = release != nil
                message = release.map { "Scrollable \($0.version.description) is available" } ?? "You’re up to date"
            } catch {
                message = Task.isCancelled ? "Check for updates" : error.localizedDescription
            }
        }
    }
}

@MainActor
struct UpdateWindow: View {
    @Environment(\.openURL) private var openURL
    @State private var release: UpdateRelease?
    @State private var checked = false
    @State private var failure: String?
    @State private var saved: URL?
    @State private var operation: Task<Void, Never>?
    @State private var status: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Check for Updates").font(.title2.bold())
            if let installed = UpdateVersion.installed() {
                Text("Running Scrollable \(installed.description)").foregroundStyle(.secondary)
            }
            if let status {
                ProgressView(status)
            } else if let saved {
                Text("Verified archive saved.").font(.headline)
                Text("Quit Scrollable, then extract the ZIP in Finder. Keep your current app in place and move the new Scrollable.app to a separate local folder. Open the new app before removing the old copy. Your library stays in its current folder.")
                Text("Preview builds are ad-hoc signed and not notarized. macOS may block the new app. If it does, keep using your current copy.")
                    .foregroundStyle(.secondary)
                Button("Show Archive in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([saved])
                }
            } else if let release {
                Text("Scrollable \(release.version.description) is available.").font(.headline)
                Text(release.artifact == nil
                     ? "A verified macOS archive is unavailable for this release."
                     : "Download and verify the GitHub release archive. Preview builds use ad-hoc signing, so macOS may block the new app.")
                HStack {
                    Button("Release Notes") { openURL(release.notes) }
                    if let artifact = release.artifact {
                        Button("Download ZIP…") { startDownload(artifact) }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else if checked {
                Text("You’re running the latest available version.")
            }
            if let failure {
                Text(failure).foregroundStyle(.red).textSelection(.enabled)
            }
            Divider()
            HStack {
                Spacer()
                if operation != nil {
                    Button("Cancel") { operation?.cancel() }
                } else {
                    Button("Check Again", action: check)
                }
            }
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: check)
        .onDisappear { operation?.cancel() }
    }

    private func check() {
        guard operation == nil else { return }
        release = nil
        checked = false
        saved = nil
        failure = nil
        status = "Checking GitHub releases…"
        operation = Task {
            defer { operation = nil; status = nil }
            do {
                guard let installed = UpdateVersion.installed() else { throw UpdateFailure.version }
                release = try await UpdateClient().check(installed: installed)
                checked = true
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }

    private func startDownload(_ artifact: UpdateRelease.Artifact) {
        guard operation == nil else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = artifact.filename
        panel.allowedContentTypes = [.zip]
        panel.message = "Choose where to save the verified ZIP. Scrollable stays open during the download."
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        failure = nil
        status = "Downloading and verifying…"
        operation = Task {
            defer { operation = nil; status = nil }
            do {
                // Stage on the destination volume so publication is an atomic move or replacement.
                let manager = FileManager.default
                let directory = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                appropriateFor: destination, create: true)
                defer { try? manager.removeItem(at: directory) }
                var archive = directory.appendingPathComponent("Verified.zip")
                try await UpdateClient().download(artifact, to: archive)
                try Task.checkCancellation()
                var properties = URLResourceValues()
                properties.quarantineProperties = [
                    kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
                    kLSQuarantineAgentNameKey as String: "Scrollable",
                    kLSQuarantineDataURLKey as String: artifact.url
                ]
                try archive.setResourceValues(properties)
                if manager.fileExists(atPath: destination.path) {
                    _ = try manager.replaceItemAt(destination, withItemAt: archive)
                } else {
                    try manager.moveItem(at: archive, to: destination)
                }
                saved = destination
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}
