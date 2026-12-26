import AppKit
import SwiftUI

@MainActor
struct UpdateSettings: View {
    let openUpdates: () -> Void
    @State private var message = "Check for updates"
    @State private var foundRelease = false
    @State private var checking = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(message).fixedSize(horizontal: false, vertical: true)
                if let version = UpdateVersion.installed() {
                    Text("Version \(version.description)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if foundRelease {
                Button("View Update", action: openUpdates).fixedSize()
            } else {
                Button("Check Now") { checking = true }
                    .fixedSize().disabled(checking)
            }
        }
        .padding(.vertical, 7)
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
                message = release.map { "Palette \($0.version.description) is available" } ?? "You’re up to date"
            } catch {
                message = Task.isCancelled ? "Check for updates" : error.localizedDescription
            }
        }
    }
}

@MainActor
struct UpdateWindow: View {
    let model: LibraryModel
    @Environment(\.openURL) private var openURL
    @State private var release: UpdateRelease?
    @State private var checked = false
    @State private var failure: String?
    @State private var operation: Task<Void, Never>?
    @State private var status: String?
    @State private var handingOff = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Check for Updates").font(.title2.bold())
            if let installed = UpdateVersion.installed() {
                Text("Running Palette \(installed.description)").foregroundStyle(.secondary)
            }
            if let status {
                ProgressView(status)
            } else if let release {
                Text("Palette \(release.version.description) is available.").font(.headline)
                Text(release.artifact == nil
                     ? "A verified macOS archive is unavailable for this release."
                     : "Palette will download and verify the update, then quit and reopen.")
                HStack {
                    Button("Release Notes") { openURL(release.notes) }
                    if let artifact = release.artifact {
                        Button("Update and Relaunch") { install(artifact, version: release.version) }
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
                if !handingOff {
                    if operation != nil {
                        Button("Cancel") { operation?.cancel() }
                    } else {
                        Button("Check Again", action: check)
                    }
                }
            }
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: check)
        .onDisappear { if !handingOff { operation?.cancel() } }
    }

    private func check() {
        guard operation == nil else { return }
        release = nil
        checked = false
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

    private func install(_ artifact: UpdateRelease.Artifact, version: UpdateVersion) {
        guard operation == nil else { return }
        if let blocker = model.libraryChangeBlocker { failure = blocker; return }
        failure = nil
        status = "Downloading and verifying…"
        operation = Task {
            defer {
                operation = nil
                handingOff = false
                status = nil
            }
            do {
                guard let installed = UpdateVersion.installed(), version > installed else { throw UpdateFailure.version }
                let app = try UpdateInstaller.installedApp(Bundle.main.bundleURL)
                let directory = try UpdateInstaller.staging(for: app)
                defer { if !handingOff { try? FileManager.default.removeItem(at: directory) } }
                let archive = directory.appendingPathComponent("Verified.zip")
                try await UpdateClient().download(artifact, to: archive)
                try Task.checkCancellation()
                status = "Validating the app…"
                try await Task.detached(priority: .userInitiated) {
                    try UpdateInstaller.prepare(archive, in: directory, current: app, version: version)
                }.value
                try Task.checkCancellation()
                // A new import, tag batch or chat can start during the download.
                if let blocker = model.libraryChangeBlocker { failure = blocker; return }
                let helper = Process()
                helper.executableURL = app.appendingPathComponent(UpdateInstaller.helperPath)
                helper.arguments = [app.path, directory.path, String(ProcessInfo.processInfo.processIdentifier),
                                    installed.description, version.description]
                try helper.run()
                handingOff = true
                status = "Restarting Palette…"
                NSApp.terminate(nil)
                await Task.detached { helper.waitUntilExit() }.value
                failure = "The update did not finish. Check again to retry."
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}
