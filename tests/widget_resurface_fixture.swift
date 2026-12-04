import AppKit
import Foundation

@main
enum WidgetResurfaceFixture {
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let vault = root.appendingPathComponent("vault")
        let files = vault.appendingPathComponent("files")
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 13, pixelsHigh: 7, bitsPerSample: 8,
                                     samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0)!
        let png = image.representation(using: .png, properties: [:])!
        try png.write(to: files.appendingPathComponent("cover.png"))
        try FileManager.default.createSymbolicLink(at: files.appendingPathComponent("alias"), withDestinationURL: files.appendingPathComponent("cover.png"))
        for bad in ["../cover.png", "/etc/passwd", "alias", "absent", ""] {
            precondition(WidgetCover.jpeg(named: bad, in: vault) == nil)
        }

        let rows = (0..<16).map { ["id": "id-\($0)", "title": "Capture \($0)", "created_at": 1000, "cover_file": "cover.png"] as [String: Any] }
        let input = try JSONSerialization.data(withJSONObject: ["captures":rows, "inbox_count":3])
        let snapshot = try await WidgetBridge.makeSnapshot(input, token: "synthetic", vault: vault, includeCovers: true)
        let limited = try await WidgetBridge.makeSnapshot(input, token: "synthetic", vault: vault, includeCovers: false)
        precondition(limited.captures.allSatisfy { $0.coverJPEG == nil })
        precondition(snapshot.inboxCount == 3 && snapshot.captures.count == 16)
        for capture in snapshot.captures {
            let jpeg = capture.coverJPEG!
            precondition(jpeg.starts(with: [0xff, 0xd8]) && jpeg.count <= WidgetCover.byteLimit)
            precondition(NSBitmapImageRep(data: jpeg)?.pixelsWide == 13)
        }

        let file = root.appendingPathComponent("snapshot.json")
        try WidgetSnapshotWriter.write(snapshot, to: file)
        let saved = try WidgetSnapshot.read(from: file)
        let start = Date(timeIntervalSince1970: 86_400 * 20_000)
        func day(_ date: Date) -> [String] {
            (0..<8).map { saved.capture(at: date.addingTimeInterval(Double($0) * WidgetSnapshot.slotDuration))!.id }
        }
        let first = day(start)
        precondition(first == day(start.addingTimeInterval(3600)) && Set(first).count == 8)
        precondition(first != day(start.addingTimeInterval(86400)))
        precondition(WidgetSnapshot.nextSlot(after: start.addingTimeInterval(60)) == start.addingTimeInterval(10800))
        try Data(#"{"vaultToken":"old","captures":[{"id":"a","title":"Before covers","createdAt":0}],"inboxCount":0}"#.utf8).write(to: file)
        let legacy = try WidgetSnapshot.read(from: file)
        precondition(legacy.capture(at: start)?.id == "a" && legacy.captures[0].coverJPEG == nil)
        try WidgetSnapshotWriter.remove(from: file)
        precondition(!FileManager.default.fileExists(atPath: file.path))
        print("Widget snapshot covers, privacy, legacy reads and daily rotation passed")
    }
}
