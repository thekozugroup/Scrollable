import AppKit
import SwiftUI

extension PostAttachment {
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
        reviewMediaCapture(MediaCaptureReview(vault: vault, destination: space, persistentReceipt: true))
    }

    func reviewMediaCapture(screenshot: URL, source: URL?, vault: URL, space: String?) {
        reviewMediaCapture(MediaCaptureReview(vault: vault, destination: space, screenshot: screenshot, source: source))
    }

    private func reviewMediaCapture(_ draft: MediaCaptureReview) {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Capture Media"
        panel.isReleasedWhenClosed = false
        let library = spaceDragLibrary
        panel.contentView = NSHostingView(rootView: MediaCaptureReviewView(
            draft: draft,
            close: {
                panel.orderOut(nil)
                panel.contentView = nil
                draft.cancel()
            },
            didSave: {
                guard draft.vault == self.vault, library == self.spaceDragLibrary else { return }
                if let capture = draft.savedCapture {
                    self.didCapture(capture, in: draft.vault, library: library, persistent: draft.persistentReceipt)
                } else {
                    self.refresh()
                    self.queueAutomaticAI(draft.savedIDs, in: draft.vault, library: library)
                }
            }
        ))
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }
}

@MainActor
final class MediaCaptureReview: ObservableObject {
    @Published var files: [URL] = []
    @Published var title = ""
    @Published var grouped: Bool
    @Published private(set) var saving = false
    let vault: URL
    let destination: String?
    let persistentReceipt: Bool
    private(set) var savedCapture: Data?
    private(set) var savedIDs: [String] = []
    @Published var takingScreenshot = false
    @Published var sourceText = ""
    var hasScreenshots: Bool { !temporaryFiles.isEmpty }
    @Published var message: String?
    @Published var previews: [URL: NSImage] = [:]
    private var temporaryFiles: Set<URL> = []
    private var active = true

    init(vault: URL, destination: String?, screenshot: URL? = nil, source: URL? = nil, persistentReceipt: Bool = false) {
        self.vault = vault
        self.destination = destination
        self.persistentReceipt = persistentReceipt
        grouped = screenshot == nil && UserDefaults.standard.bool(forKey: "capture.groupFiles")
        if let screenshot {
            sourceText = source?.absoluteString ?? ""
            addScreenshot(screenshot)
        }
    }

    func save() async -> Bool {
        guard active, !saving, !takingScreenshot, !files.isEmpty, !grouped || files.count <= 64 else { return false }
        let text = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = hasScreenshots && !text.isEmpty ? ScreenshotSource.webURL(text) : nil
        if hasScreenshots && !text.isEmpty && source == nil {
            message = "Enter an HTTP or HTTPS source URL, or leave it blank."
            return false
        }
        saving = true
        defer { saving = false }
        message = nil
        let scoped = files.filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        let result = await Self.persist(files: files, grouped: grouped,
                                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                        destination: destination, vault: vault,
                                        screenshots: temporaryFiles, source: source)
        savedCapture = result.capture
        savedIDs = result.ids
        for file in result.saved { remove(file) }
        if !result.errors.isEmpty { message = result.errors.joined(separator: "\n") }
        return result.errors.isEmpty
    }

    static func persist(files: [URL], grouped: Bool, title: String, destination: String?, vault: URL,
                        screenshots: Set<URL> = [], source: URL? = nil) async -> (saved: [URL], errors: [String], capture: Data?, ids: [String]) {
        guard !files.isEmpty else { return ([], [], nil, []) }
        var saved: [URL] = []
        var failures: [String] = []
        var receipt: Data?
        var ids: [String] = []
        if grouped {
            do {
                let attachments = try PostAttachment.ordered(files)
                var text: [String] = []
                var remaining = ContentExtraction.byteLimit
                for file in files where remaining > 0 {
                    try Task.checkCancellation()
                    let extracted = try? await ContentExtraction.fields(for: file)
                    guard let body = (extracted?["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !body.isEmpty else { continue }
                    let separator = text.isEmpty ? 0 : 2
                    guard remaining > separator else { break }
                    let capacity = remaining - separator
                    let bytes = body.utf8
                    if let cutoff = bytes.index(bytes.startIndex, offsetBy: capacity, limitedBy: bytes.endIndex),
                       cutoff < bytes.endIndex {
                        var boundary = cutoff
                        while bytes[boundary] & 0xC0 == 0x80 { bytes.formIndex(before: &boundary) }
                        if boundary != bytes.startIndex { text.append(String(decoding: bytes[..<boundary], as: UTF8.self)) }
                        break
                    }
                    text.append(body)
                    remaining -= bytes.count + separator
                }
                try Task.checkCancellation()
                var args: [String: Any] = [
                    "title": title.isEmpty ? "Media Post" : title,
                    "kind": "post",
                    "body": text.joined(separator: "\n\n"),
                    "attachments": attachments.map { ["path": $0.path, "kind": $0.kind] }
                ]
                if let destination { args["spaces"] = [destination] }
                if files.contains(where: screenshots.contains) { args["url"] = source?.absoluteString }
                receipt = try await VaultRPC.call("save", args, vault: vault)
                saved = files
            } catch { failures.append(error.localizedDescription) }
        } else {
            for file in files {
                do {
                    var fields = try await ContentExtraction.fields(for: file)
                    fields["space"] = destination
                    if screenshots.contains(file) {
                        fields["url"] = source?.absoluteString
                    } else {
                        fields["file_picker_source"] = true
                    }
                    let data = try await VaultRPC.call("save", fields, vault: vault)
                    if files.count == 1 { receipt = data }
                    if let item = try? JSONDecoder().decode(Capture.self, from: data) { ids.append(item.id) }
                    saved.append(file)
                } catch { failures.append("\(file.lastPathComponent): \(error.localizedDescription)") }
            }
        }
        return (saved, failures, receipt, ids)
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
        guard active, !takingScreenshot, !saving else { return }
        let source = ScreenshotSource.frontmost()
        takingScreenshot = true
        ScreenshotPermission.run(isActive: { [weak self] in self?.active == true }, onCancel: { [weak self] in
            self?.takingScreenshot = false
        }, onReady: { [weak self] in
            self?.takeScreenshot(source: source)
        })
    }

    private func takeScreenshot(source: URL?) {
        guard active, takingScreenshot, !saving else { return }
        message = nil
        Self.captureScreenshot { [weak self] result in
            guard let self, self.active else {
                if case .success(let file?) = result { try? FileManager.default.removeItem(at: file) }
                return
            }
            self.takingScreenshot = false
            switch result {
            case .success(let file?):
                if !self.hasScreenshots && self.sourceText.isEmpty { self.sourceText = source?.absoluteString ?? "" }
                self.addScreenshot(file)
            case .success(nil): break
            case .failure(let error): self.message = error.localizedDescription
            }
        }
    }

    static func captureScreenshot(completion: @escaping @MainActor (Result<URL?, Error>) -> Void) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Screenshot-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-s", "-x", file.path]
        process.terminationHandler = { process in
            Task { @MainActor in
                if process.terminationStatus == 0, FileManager.default.fileExists(atPath: file.path) {
                    completion(.success(file))
                } else {
                    try? FileManager.default.removeItem(at: file)
                    completion(.success(nil))
                }
            }
        }
        do { try process.run() }
        catch {
            try? FileManager.default.removeItem(at: file)
            completion(.failure(error))
        }
    }

    private func addScreenshot(_ file: URL) {
        temporaryFiles.insert(file)
        add([file])
        if !files.contains(file) { remove(file) }
    }

    func remove(_ file: URL) {
        files.removeAll { $0 == file }
        previews[file] = nil
        if temporaryFiles.remove(file) != nil {
            try? FileManager.default.removeItem(at: file)
            if temporaryFiles.isEmpty { sourceText = "" }
        }
    }

    func cancel() {
        active = false
        for file in temporaryFiles { remove(file) }
    }
}

private struct MediaCaptureReviewView: View {
    @ObservedObject var draft: MediaCaptureReview
    let close: () -> Void
    let didSave: () -> Void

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
                                    draft.remove(file)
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
            if draft.hasScreenshots {
                TextField("Source URL", text: $draft.sourceText, prompt: Text("Optional HTTP or HTTPS URL"))
            }
            if let message = draft.message { Text(message).foregroundStyle(.red) }
            HStack {
                Button("Screenshot", systemImage: "camera.viewfinder") { draft.screenshot() }
                    .disabled(draft.takingScreenshot)
                Button("Add Files", systemImage: "plus") { draft.addFiles() }
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button(draft.grouped ? "Create Post" : "Save") {
                    Task {
                        let finished = await draft.save()
                        didSave()
                        if finished { close() }
                    }
                }
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled(draft.takingScreenshot || draft.files.isEmpty || (draft.grouped && draft.files.count > 64))
            }
            .disabled(draft.saving)
        }
        .disabled(draft.saving)
        .padding(16)
        .dropDestination(for: URL.self) { urls, _ in
            guard !draft.saving else { return false }
            draft.add(urls)
            return urls.contains(where: \.isFileURL)
        }
    }

    private func move(_ index: Int, by offset: Int) {
        guard draft.files.indices.contains(index), draft.files.indices.contains(index + offset) else { return }
        draft.files.swapAt(index, index + offset)
    }
}
