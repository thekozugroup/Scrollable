import SwiftUI

struct ReaderAnnotation: Codable, Identifiable, Equatable {
    let key: String
    let kind: String
    let text: String
    let page: Int?
    let start: Int?
    let length: Int?
    let quote: String?
    var created_at: Int?
    var sourceId: String?
    var textPrefix: String?
    var textSuffix: String?
    var pdfSourceSHA256: String?
    var pdfRects: [PDFAnchorRect]?

    var id: String { key }
    var anchor: ReaderAnchor? {
        guard let quote, !quote.isEmpty else { return nil }
        let range = start.flatMap { start in length.map { NSRange(location: start, length: $0) } }
        return ReaderAnchor(page: page, range: range, quote: quote, prefix: textPrefix, suffix: textSuffix)
    }

    var color: NSColor {
        (kind == "comment" ? NSColor.systemOrange : NSColor.systemYellow).withAlphaComponent(0.45)
    }
}

struct PDFAnchorRect: Codable, Equatable {
    let pageIndex: Int
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}

struct ReaderAnchor: Equatable {
    // Page indexes are zero-based. Ranges use UTF-16 offsets in the page or article.
    let page: Int?
    let range: NSRange?
    let quote: String
    let prefix: String?
    let suffix: String?

    init(page: Int?, range: NSRange?, quote: String, prefix: String? = nil, suffix: String? = nil) {
        self.page = page
        self.range = range
        self.quote = quote
        self.prefix = prefix
        self.suffix = suffix
    }

    init?(page: Int?, range: NSRange, source: String) {
        let text = source as NSString
        guard Self.isValid(range, in: text) else { return nil }
        let quote = text.substring(with: range)
        guard !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.init(page: page, range: range, quote: quote)
    }

    func resolved(in source: String) -> NSRange? {
        guard !quote.isEmpty else { return nil }
        let text = source as NSString
        if let range, Self.isValid(range, in: text), text.substring(with: range) == quote { return range }
        let first = text.range(of: quote, options: .literal)
        guard Self.isValid(first, in: text) else { return nil }
        let end = first.location + 1
        let remainder = NSRange(location: end, length: text.length - end)
        if text.range(of: quote, options: .literal, range: remainder).location == NSNotFound { return first }
        // Imported context can distinguish repeated quotes when exactly one full anchor matches.
        let before = prefix ?? ""
        let after = suffix ?? ""
        guard !before.isEmpty || !after.isEmpty else { return nil }
        let context = before + quote + after
        let match = text.range(of: context, options: .literal)
        guard match.location != NSNotFound else { return nil }
        let next = match.location + 1
        let remaining = NSRange(location: next, length: text.length - next)
        guard text.range(of: context, options: .literal, range: remaining).location == NSNotFound else { return nil }
        let resolved = NSRange(location: match.location + before.utf16.count, length: first.length)
        return Self.isValid(resolved, in: text) ? resolved : nil
    }

    private static func isValid(_ range: NSRange, in text: NSString) -> Bool {
        range.location >= 0 && range.location < text.length &&
        range.length > 0 && range.length <= text.length - range.location &&
        text.rangeOfComposedCharacterSequences(for: range) == range
    }
}

struct ReaderAnnotationJump {
    let token = UUID()
    let annotation: ReaderAnnotation
}

private struct ReaderHighlightActionKey: EnvironmentKey {
    static let defaultValue: ((ReaderAnchor) -> Void)? = nil
}

extension EnvironmentValues {
    var readerHighlightAction: ((ReaderAnchor) -> Void)? {
        get { self[ReaderHighlightActionKey.self] }
        set { self[ReaderHighlightActionKey.self] = newValue }
    }
}

struct AnnotatedReader<Surface: View>: View {
    let itemID: String
    let vault: URL
    let surface: ([ReaderAnnotation], ReaderAnnotationJump?, @escaping (ReaderAnchor?) -> Void) -> Surface
    @State private var annotations: [ReaderAnnotation] = []
    @State private var selection: ReaderAnchor?
    @State private var jump: ReaderAnnotationJump?
    @State private var draft: String?
    @State private var draftAnchor: ReaderAnchor?
    @State private var showAnnotations = false
    @State private var ready = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Highlight", systemImage: "highlighter") {
                    if let selection { add(kind: "highlight", text: "", anchor: selection) }
                }
                .disabled(selection == nil || !ready || busy)
                .help("Select text to highlight it")

                Button("Add Note", systemImage: "note.text.badge.plus") {
                    error = nil
                    draftAnchor = selection
                    draft = ""
                }
                .disabled(!ready || busy)
                .help("Select text to attach a note, or add a note for the whole capture")

                Button("Annotations (\(annotations.count))", systemImage: "list.bullet") {
                    showAnnotations.toggle()
                }
                .popover(isPresented: $showAnnotations, arrowEdge: .bottom) { annotationList }
            }
            if let error {
                HStack {
                    Text(error).foregroundStyle(.red).textSelection(.enabled)
                    if !ready {
                        Button("Retry") { Task { await load() } }.disabled(busy)
                    }
                }
                .font(.callout)
            }
            surface(annotations, jump) { selection = $0 }
                .environment(\.readerHighlightAction, ready && !busy ? { anchor in
                    add(kind: "highlight", text: "", anchor: anchor)
                } : nil)
        }
        .task { await load() }
        .sheet(isPresented: Binding(get: { draft != nil }, set: { if !$0 && !busy { draft = nil } })) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Add Note").font(.headline)
                if let quote = draftAnchor?.quote {
                    Text(quote).foregroundStyle(.secondary).lineLimit(3)
                }
                TextEditor(text: Binding(get: { draft ?? "" }, set: { draft = $0 }))
                    .frame(minHeight: 100)
                    .accessibilityLabel("Annotation note")
                if let error { Text(error).foregroundStyle(.red).font(.callout) }
                HStack {
                    Spacer()
                    Button("Cancel") { draft = nil }.keyboardShortcut(.cancelAction).disabled(busy)
                    Button("Save") {
                        let text = (draft ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        add(kind: "comment", text: text, anchor: draftAnchor)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || (draft ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
            .frame(width: 360)
        }
    }

    private var annotationList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if annotations.isEmpty {
                    Text("No annotations yet.").foregroundStyle(.secondary)
                }
                ForEach(annotations) { annotation in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(annotation.kind == "comment" ? "Note" : "Highlight")
                                .font(.caption.weight(.semibold))
                            if !annotation.text.isEmpty {
                                Text(annotation.text).textSelection(.enabled)
                            }
                            if let quote = annotation.quote {
                                Button {
                                    showAnnotations = false
                                    jump = ReaderAnnotationJump(annotation: annotation)
                                } label: {
                                    Text(quote).lineLimit(3).multilineTextAlignment(.leading)
                                }
                                .buttonStyle(.link)
                                .help("Go to annotated text")
                            }
                        }
                        Spacer()
                        if let quote = annotation.quote, !quote.isEmpty {
                            Button("Copy Quote", systemImage: "doc.on.doc") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(quote, forType: .string)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                        Button(role: .destructive) { remove(annotation) } label: {
                            Image(systemName: "trash").accessibilityLabel("Delete annotation")
                        }
                        .buttonStyle(.borderless)
                        .disabled(busy)
                    }
                }
            }
            .padding()
        }
        .frame(width: 320, height: 230)
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let data = try await VaultRPC.call("annotations", ["id": itemID, "include_anchor_hints": true], vault: vault)
            try Task.checkCancellation()
            annotations = try JSONDecoder().decode([ReaderAnnotation].self, from: data)
            ready = true
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = "Could not load annotations. \(error.localizedDescription)"
        }
    }

    private func add(kind: String, text: String, anchor: ReaderAnchor?) {
        var args: [String: Any] = ["id": itemID, "kind": kind, "text": text]
        if let anchor {
            args["page"] = anchor.page
            args["start"] = anchor.range?.location
            args["length"] = anchor.range?.length
            args["quote"] = anchor.quote
        }
        mutate(errorPrefix: "Could not save annotation.") {
            let data = try await VaultRPC.call("add_annotation", args, vault: vault)
            annotations.append(try JSONDecoder().decode(ReaderAnnotation.self, from: data))
            if kind == "comment" { draft = nil }
        }
    }

    private func remove(_ annotation: ReaderAnnotation) {
        mutate(errorPrefix: "Could not delete annotation.") {
            _ = try await VaultRPC.call("delete_annotation", ["id": itemID, "key": annotation.key], vault: vault)
            annotations.removeAll { $0.id == annotation.id }
        }
    }

    private func mutate(errorPrefix: String, _ operation: @escaping () async throws -> Void) {
        guard ready, !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do { try await operation() }
            catch { self.error = "\(errorPrefix) \(error.localizedDescription)" }
        }
    }
}
