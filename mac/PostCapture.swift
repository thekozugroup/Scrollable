import AppKit
import SwiftUI

struct PostAttachment: Codable, Equatable {
    let path: String
    let kind: String

    var fileURL: URL? {
        guard path.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func ordered(_ files: [URL]) throws -> [PostAttachment] {
        try files.map { file in
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey])
            guard file.isFileURL, values.isRegularFile == true else {
                throw LibraryFailure("Could not import \(file.lastPathComponent). Choose regular files.")
            }
            return PostAttachment(path: file.path, kind: ContentExtraction.attachmentKind(for: file, type: values.contentType))
        }
    }
}

extension LibraryModel {
    func reviewMediaCapture() {
        let draft = MediaCaptureReview()
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Capture Media"
        panel.contentView = NSHostingView(rootView: MediaCaptureReviewView(draft: draft))
        panel.center()
        let result = NSApp.runModal(for: panel)
        panel.orderOut(nil)
        panel.contentView = nil
        guard result == .OK else {
            draft.cleanTemporaryFiles()
            return
        }

        let files = draft.files
        let grouped = draft.grouped
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = vault
        let destination = space
        Task {
            let scoped = files.filter { $0.startAccessingSecurityScopedResource() }
            defer {
                scoped.forEach { $0.stopAccessingSecurityScopedResource() }
                draft.cleanTemporaryFiles()
            }
            let failures = await MediaCaptureReview.persist(files: files, grouped: grouped, title: title,
                                                           destination: destination, vault: target)
            if target == vault {
                refresh()
                if !failures.isEmpty { error = failures.joined(separator: "\n") }
            }
        }
    }
}

@MainActor
final class MediaCaptureReview: ObservableObject {
    @Published var files: [URL] = []
    @Published var title = ""
    @Published var grouped = false
    @Published var takingScreenshot = false
    @Published var message: String?
    @Published var previews: [URL: NSImage] = [:]
    private var temporaryFiles: [URL] = []

    static func persist(files: [URL], grouped: Bool, title: String, destination: String?, vault: URL) async -> [String] {
        guard !files.isEmpty else { return [] }
        var failures: [String] = []
        if grouped {
            do {
                let attachments = try PostAttachment.ordered(files)
                var args: [String: Any] = [
                    "title": title.isEmpty ? "Media Post" : title,
                    "kind": "post",
                    "attachments": attachments.map { ["path": $0.path, "kind": $0.kind] }
                ]
                if let destination { args["spaces"] = [destination] }
                _ = try await VaultRPC.call("save", args, vault: vault)
            } catch { failures.append(error.localizedDescription) }
        } else {
            for file in files {
                do {
                    var fields = try await ContentExtraction.fields(for: file)
                    fields["space"] = destination
                    _ = try await VaultRPC.call("save", fields, vault: vault)
                } catch { failures.append("\(file.lastPathComponent): \(error.localizedDescription)") }
            }
        }
        return failures
    }

    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && !files.contains(url) {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            files.append(url)
            if let image = ReaderImageInsights.thumbnail(for: url, maxPixels: 160) {
                previews[url] = NSImage(cgImage: image, size: .zero)
            }
        }
        if title.isEmpty { title = files.first?.deletingPathExtension().lastPathComponent ?? "" }
    }

    func addFiles() {
        let picker = NSOpenPanel()
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        picker.prompt = "Add Files"
        if picker.runModal() == .OK { add(picker.urls) }
    }

    func screenshot() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("scrollable-review-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", file.path]
        takingScreenshot = true
        message = nil
        temporaryFiles.append(file)
        process.terminationHandler = { [weak self] process in
            Task { @MainActor in
                guard let self else {
                    try? FileManager.default.removeItem(at: file)
                    return
                }
                self.takingScreenshot = false
                if process.terminationStatus == 0 { self.add([file]) }
            }
        }
        do { try process.run() } catch {
            takingScreenshot = false
            message = error.localizedDescription
        }
    }

    func cleanTemporaryFiles() {
        temporaryFiles.forEach { try? FileManager.default.removeItem(at: $0) }
    }
}

private struct MediaCaptureReviewView: View {
    @ObservedObject var draft: MediaCaptureReview

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draft.files.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down").font(.largeTitle)
                    Text("Drop files here").font(.headline)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            } else {
                HStack {
                    Text("\(draft.files.count) \(draft.files.count == 1 ? "file" : "files") selected").font(.headline)
                    Spacer()
                    Button("Copy All") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects(draft.files.map { $0 as NSURL })
                    }
                }
                List {
                    ForEach(draft.files, id: \.self) { file in
                        if let index = draft.files.firstIndex(of: file) {
                            HStack {
                                if let image = draft.previews[file] {
                                    Image(nsImage: image).resizable().scaledToFit().frame(width: 48, height: 36)
                                } else {
                                    Image(systemName: "doc").frame(width: 48, height: 36)
                                }
                                Text(file.lastPathComponent).lineLimit(1)
                                Spacer()
                                if draft.grouped {
                                    Button("Move Up", systemImage: "chevron.up") { move(index, by: -1) }.disabled(index == 0)
                                    Button("Move Down", systemImage: "chevron.down") { move(index, by: 1) }
                                        .disabled(index + 1 == draft.files.count)
                                }
                                Button("Remove", systemImage: "xmark.circle") {
                                    draft.files.remove(at: index)
                                    draft.previews[file] = nil
                                }
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                    }
                }
                Toggle("Group as one post", isOn: $draft.grouped)
                if draft.grouped {
                    TextField("Post title", text: $draft.title)
                    if draft.files.count > 64 {
                        Text("A post can contain up to 64 files.").foregroundStyle(.secondary)
                    }
                }
            }
            if let message = draft.message { Text(message).foregroundStyle(.red) }
            HStack {
                Button("Screenshot", systemImage: "camera.viewfinder") { draft.screenshot() }
                Button("Add Files", systemImage: "plus") { draft.addFiles() }
                Spacer()
                Button("Cancel") { NSApp.stopModal(withCode: .cancel) }.keyboardShortcut(.cancelAction)
                Button(draft.grouped ? "Create Post" : "Capture") { NSApp.stopModal(withCode: .OK) }
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled(draft.files.isEmpty || (draft.grouped && draft.files.count > 64))
            }
            .disabled(draft.takingScreenshot)
        }
        .padding(16)
        .dropDestination(for: URL.self) { urls, _ in
            draft.add(urls)
            return urls.contains(where: \.isFileURL)
        }
    }

    private func move(_ index: Int, by offset: Int) {
        guard draft.files.indices.contains(index), draft.files.indices.contains(index + offset) else { return }
        draft.files.swapAt(index, index + offset)
    }
}
