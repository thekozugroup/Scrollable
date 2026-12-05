// Compile with LibraryModel.swift, ContentExtraction.swift, LaterNotifications.swift,
// ReaderAnnotations.swift, and ReaderAnnotationSurfaces.swift. Run the executable
// with the Scrollable helper path and a new disposable scratch directory.
import AppKit
import CoreText
import CryptoKit
import PDFKit
import Foundation

@main
struct PDFRoundTrip {
    static func main() throws {
        precondition(CommandLine.arguments.count == 3)
        let helper = URL(fileURLWithPath: CommandLine.arguments[1])
        let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let pdf = root.appendingPathComponent("synthetic.pdf")
        var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let context = CGContext(pdf as CFURL, mediaBox: &bounds, nil) else { fatalError("PDF context") }
        for index in 0..<80 {
            context.beginPDFPage(nil)
            let text = NSAttributedString(string: "Page \(index + 1): synthetic anchor passage", attributes: [.font: NSFont.systemFont(ofSize: 18)])
            let line = CTLineCreateWithAttributedString(text)
            context.textPosition = CGPoint(x: 50, y: 700)
            CTLineDraw(line, context)
            if index == 79 {
                context.textPosition = CGPoint(x: 70, y: 500)
                CTLineDraw(line, context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        let vault = root.appendingPathComponent("vault", isDirectory: true)
        func rpc(_ op: String, _ args: [String: Any]) throws -> Data {
            let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
            process.executableURL = helper
            process.arguments = ["rpc", "--vault", vault.path]
            process.standardInput = input; process.standardOutput = output; process.standardError = errors
            try process.run()
            try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: ["op": op, "args": args]))
            try input.fileHandleForWriting.close()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { fatalError(String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)) }
            return data
        }
        func object(_ data: Data) throws -> [String: Any] { try JSONSerialization.jsonObject(with: data) as! [String: Any] }
        let saved = try object(rpc("save", ["title": "Synthetic thin PDF", "kind": "pdf"]))
        let id = saved["id"] as! String
        let repaired = try object(rpc("update", ["id": id, "file": pdf.path, "kind": "pdf"]))
        let managed = URL(fileURLWithPath: repaired["file"] as! String)
        guard let document = PDFDocument(url: managed), document.pageCount == 80,
              let page = document.page(at: 70), let text = page.string else { fatalError("PDF reopen") }
        let range = (text as NSString).range(of: "synthetic anchor passage")
        precondition(range.location != NSNotFound)
        let original = try object(rpc("add_annotation", ["id": id, "kind": "highlight", "text": "", "page": 70, "start": range.location, "length": range.length, "quote": "synthetic anchor passage"]))
        let annotations = try JSONDecoder().decode([ReaderAnnotation].self, from: rpc("annotations", ["id": id]))
        guard let annotation = annotations.first(where: { $0.key == original["key"] as? String }),
              let reopened = PDFDocument(url: managed),
              let selection = CapturePDFView.selection(for: annotation, in: reopened) else { fatalError("annotation restore") }
        precondition(selection.string == "synthetic anchor passage")
        precondition(selection.pages.count == 1 && reopened.index(for: selection.pages[0]) == 70)
        let quoteOnly = ReaderAnnotation(key: "imported", kind: "highlight", text: "", page: 70,
                                         start: nil, length: nil, quote: "synthetic anchor passage")
        let imported = CapturePDFView.selection(for: quoteOnly, in: reopened)
        precondition(imported?.string == selection.string && imported?.pages.first == selection.pages.first)
        let savedPDF = try Data(contentsOf: managed)
        let checksum = SHA256.hash(data: savedPDF).map { String(format: "%02x", $0) }.joined()
        guard let verified = CapturePDFView.verifiedOriginal(at: managed, in: vault, expectedHash: checksum),
              let last = verified.page(at: 79), let repeatedText = last.string else { fatalError("PDF checksum") }
        let duplicate = "Page 80: synthetic anchor passage"
        let expected = (repeatedText as NSString).range(of: duplicate, options: [.literal, .backwards])
        let geometry = last.selection(for: expected)!.bounds(for: last)
        var anchored = ReaderAnnotation(key: "imported-pdf", kind: "highlight", text: "", page: 79,
                                        start: nil, length: nil, quote: duplicate)
        anchored.pdfSourceSHA256 = checksum
        anchored.pdfRects = [PDFAnchorRect(pageIndex: 79, x: geometry.minX / bounds.width,
                                           y: geometry.minY / bounds.height, width: geometry.width / bounds.width,
                                           height: geometry.height / bounds.height)]
        precondition(CapturePDFView.selection(for: anchored, in: verified) == nil)
        let selected = CapturePDFView.selection(for: anchored, in: verified, verifiedHash: checksum)
        precondition(selected?.range(at: 0, on: last) == expected)
        last.rotation = 90
        precondition(CapturePDFView.selection(for: anchored, in: verified, verifiedHash: checksum) == nil)
        last.rotation = 0
        let actualRects = anchored.pdfRects
        anchored.pdfRects = [PDFAnchorRect(pageIndex: 79, x: 0.5, y: 0.9, width: 1, height: 1)]
        precondition(CapturePDFView.selection(for: anchored, in: verified, verifiedHash: checksum) == nil)
        anchored.pdfRects = actualRects
        let view = PDFView(frame: CGRect(x: 0, y: 0, width: 600, height: 500))
        view.document = reopened
        let controls = PDFReaderControls()
        controls.attach(view)
        controls.go(0)
        precondition(controls.page == 1)
        controls.go(71)
        precondition(controls.page == 71)
        controls.go(81)
        precondition(controls.page == 71)
        controls.query = "Page 71: synthetic anchor passage"
        controls.search()
        precondition(controls.matchCount == 1 && controls.matchIndex == 1 && controls.page == 71)
        precondition(view.currentPage.map { reopened.index(for: $0) } == 70)
        precondition(view.currentSelection?.string == "Page 71: synthetic anchor passage")
        controls.next(); controls.previous()
        precondition(controls.matchIndex == 1)
        controls.cancel()
        precondition(controls.matchCount == 0 && controls.matchIndex == 0 && !controls.searchOpen)
        controls.query = "synthetic anchor passage"
        controls.search()
        precondition(controls.matchCount == 81)
        controls.next()
        precondition(controls.matchIndex == 2)
        precondition(view.currentPage.map { reopened.index(for: $0) } == 1)
        controls.previous()
        precondition(controls.matchIndex == 1)
        precondition(view.currentPage.map { reopened.index(for: $0) } == 0)
        let other = PDFDocument()
        other.insert(reopened.page(at: 0)!, at: 0)
        view.document = other
        controls.cancel(); controls.attach(view)
        precondition(controls.count == 1 && controls.matchCount == 0)
        try other.dataRepresentation()!.write(to: managed, options: .atomic)
        precondition(PDFDocument(url: managed)?.pageCount == 1)
        precondition(CapturePDFView.verifiedOriginal(at: managed, in: vault, expectedHash: checksum) == nil)
        print("PDF repair, toolbar navigation, search and selection roundtrip passed")
    }
}
