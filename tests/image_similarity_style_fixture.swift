import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct ImageSimilarityStyleFixture {
    enum Subject: String, CaseIterable {
        case house, sailboat, tree
    }

    enum Style: String, CaseIterable {
        case outline, poster, print
    }

    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let vault = root.appendingPathComponent("Library")
        let search = VaultImageSearch(cacheRoot: root.appendingPathComponent("Features"))
        var captures: [(subject: Subject, style: Style, capture: Capture)] = []
        for style in Style.allCases {
            for subject in Subject.allCases {
                let title = "\(style.rawValue)-\(subject.rawValue)"
                let capture = try await save(title, subject: subject, style: style, root: root, vault: vault)
                captures.append((subject, style, capture))
            }
        }

        var styleFirst = 0, subjectFirst = 0, styleHits = 0, subjectHits = 0
        for anchor in captures {
            let matches = try await search.search(itemID: anchor.capture.id,
                file: URL(fileURLWithPath: anchor.capture.file!), vault: vault)
            let ids = matches.map(\.id)
            precondition(ids.count == 3 && Set(ids).count == 3 && !ids.contains(anchor.capture.id))
            let ranked = ids.map { id in captures.first { $0.capture.id == id }! }
            styleFirst += ranked.first?.style == anchor.style ? 1 : 0
            subjectFirst += ranked.first?.subject == anchor.subject ? 1 : 0
            styleHits += ranked.filter { $0.style == anchor.style }.count
            subjectHits += ranked.filter { $0.subject == anchor.subject }.count
            print("\(anchor.capture.title): \(matches.map(\.title).joined(separator: ", "))")
        }
        print("Same style, different subject: rank 1 \(styleFirst)/\(captures.count), top 3 \(styleHits)/\(captures.count * 2)")
        print("Same subject, different style: rank 1 \(subjectFirst)/\(captures.count), top 3 \(subjectHits)/\(captures.count * 2)")

        let anchor = captures[0]
        let file = URL(fileURLWithPath: anchor.capture.file!)
        let duplicate = try await save("Outline house duplicate", subject: anchor.subject, style: anchor.style,
                                       root: root, vault: vault)
        let beforeTrash = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(beforeTrash.first?.id == duplicate.id)
        _ = try await VaultRPC.call("update", ["id": duplicate.id, "trashed": true], vault: vault)
        let afterTrash = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(afterTrash.count == 3 && !afterTrash.contains { $0.id == duplicate.id })
    }

    private static func save(_ title: String, subject: Subject, style: Style, root: URL, vault: URL) async throws -> Capture {
        let file = root.appendingPathComponent("\(title).png")
        try draw(subject, style: style, to: file)
        let data = try await VaultRPC.call("save", ["title": title, "kind": "image", "file": file.path], vault: vault)
        return try JSONDecoder().decode(Capture.self, from: data)
    }

    private static func draw(_ subject: Subject, style: Style, to file: URL) throws {
        let canvas = CGRect(x: 0, y: 0, width: 240, height: 240)
        let context = CGContext(data: nil, width: 240, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let ink: CGColor
        switch style {
        case .outline:
            context.setFillColor(gray: 0.96, alpha: 1)
            ink = CGColor(gray: 0.09, alpha: 1)
        case .poster:
            context.setFillColor(red: 0.24, green: 0.06, blue: 0.68, alpha: 1)
            ink = CGColor(red: 1, green: 0.76, blue: 0.05, alpha: 1)
        case .print:
            context.setFillColor(red: 0.83, green: 0.73, blue: 0.56, alpha: 1)
            ink = CGColor(red: 0.33, green: 0.15, blue: 0.09, alpha: 1)
        }
        context.fill(canvas)
        context.setFillColor(ink)
        context.setStrokeColor(ink)
        context.setLineWidth(style == .outline ? 2 : 4)
        context.setLineJoin(.round)
        if style == .print {
            for y in stride(from: 14, to: 228, by: 5) {
                for x in stride(from: 12 + (y % 2), to: 227, by: 7) {
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }

        func polygon(_ corners: [(CGFloat, CGFloat)]) {
            context.beginPath()
            context.addLines(between: corners.map { CGPoint(x: $0.0, y: $0.1) })
            context.closePath()
            context.drawPath(using: style == .outline ? .stroke : .fill)
        }

        switch subject {
        case .house:
            polygon([(56, 119), (120, 175), (184, 119), (175, 119), (175, 62), (65, 62), (65, 119)])
        case .sailboat:
            polygon([(62, 88), (184, 88), (159, 62), (83, 62)])
            polygon([(120, 165), (120, 95), (64, 95)])
            polygon([(128, 155), (171, 95), (128, 95)])
        case .tree:
            polygon([(120, 183), (166, 112), (151, 112), (181, 84), (130, 84), (130, 58), (110, 58), (110, 84), (60, 84), (89, 112), (74, 112)])
        }
        let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
