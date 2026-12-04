import AppKit
import PDFKit
import SwiftUI

@main
struct MediaCaptureFixtures {
    @MainActor
    static func main() async throws {
        precondition(CaptureShortcuts.action(for: 1) == "ScrollableGlobalCapture")
        precondition(CaptureShortcuts.action(for: 2) == "ScrollableSearch")
        precondition(CaptureShortcuts.action(for: 3) == "ScrollableScreenshot")
        precondition(CaptureShortcuts.action(for: 99) == nil)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let pdf = directory.appendingPathComponent("fixture.pdf")
        let png = directory.appendingPathComponent("fixture.png")
        let text = directory.appendingPathComponent("fixture.txt")
        try writePDF(pdf)
        try writePNG(png)
        try "Synthetic text attachment".write(to: text, atomically: true, encoding: .utf8)

        let mixed = [pdf, png, text]
        let originals = try mixed.map { try Data(contentsOf: $0) }
        let extra = (1...3).map { directory.appendingPathComponent("extra-\($0).txt") }
        for file in extra {
            try "Extra synthetic capture".write(to: file, atomically: true, encoding: .utf8)
        }

        let vault = directory.appendingPathComponent("Synthetic Vault", isDirectory: true)
        let review = MediaCaptureReview()
        precondition(review.files.isEmpty && !review.grouped)
        review.add(mixed + extra)
        precondition(review.files == mixed + extra && review.previews[png] != nil)
        let separateErrors = await MediaCaptureReview.persist(
            files: review.files, grouped: review.grouped, title: review.title, destination: nil, vault: vault
        )
        precondition(separateErrors.isEmpty, separateErrors.joined(separator: "\n"))
        let separate = try await captures(vault: vault)
        precondition(separate.count == 6 && separate.allSatisfy { $0.kind != "post" && $0.file != nil })
        precondition(Set(separate.map(\.title)).isSuperset(of: ["extra-1", "extra-2", "extra-3"]))

        // Review order intentionally differs from the original picker order.
        review.files = [png, text, pdf]
        review.grouped = true
        let groupErrors = await MediaCaptureReview.persist(
            files: review.files, grouped: review.grouped, title: "Mixed post", destination: nil, vault: vault
        )
        precondition(groupErrors.isEmpty, groupErrors.joined(separator: "\n"))
        let all = try await captures(vault: vault)
        precondition(all.count == 7)
        let posts = all.filter { $0.kind == "post" }
        precondition(posts.count == 1 && posts[0].title == "Mixed post")
        let reopened = try await PostReader<EmptyView>.load(id: posts[0].id, vault: vault)
        precondition(reopened.map(\.kind) == ["image", "text", "pdf"])
        precondition(reopened.first?.path == posts[0].file)
        let managed = reopened.compactMap(\.fileURL)
        precondition(managed.count == 3 && managed.allSatisfy { $0.path.hasPrefix(vault.path + "/") })

        let saved = try managed.map { try Data(contentsOf: $0) }
        precondition(saved == [originals[1], originals[2], originals[0]])
        let image = NSImage(contentsOf: managed[0])
        precondition(image?.representations.first?.pixelsWide == 64)
        precondition(image?.representations.first?.pixelsHigh == 32)
        let note = try ContentExtraction.readText(managed[1])
        precondition(note == "Synthetic text attachment")
        let pdfView = PDFView()
        pdfView.document = PDFDocument(url: managed[2])
        precondition(pdfView.document?.pageCount == 1)
        precondition(pdfView.document?.page(at: 0)?.string?.contains("Synthetic PDF attachment") == true)
        let originalsAfter = try mixed.map { try Data(contentsOf: $0) }
        precondition(originalsAfter == originals)
        print("Media capture fixtures passed: six default captures and one ordered PNG/text/PDF post.")
        try await AgentSelectionFixtures.run(in: directory)
    }

    private static func captures(vault: URL) async throws -> [Capture] {
        let data = try await VaultRPC.call("list", [:], vault: vault)
        return try JSONDecoder().decode([Capture].self, from: data)
    }

    @MainActor
    private static func writePDF(_ url: URL) throws {
        let canvas = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        let label = NSTextField(labelWithString: "Synthetic PDF attachment")
        label.frame = canvas.bounds
        canvas.addSubview(label)
        try canvas.dataWithPDF(inside: canvas.bounds).write(to: url)
    }

    @MainActor
    private static func writePNG(_ url: URL) throws {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 32,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: 64, height: 32).fill()
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}
