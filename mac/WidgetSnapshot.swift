import CryptoKit
import Darwin
import Foundation

struct SharedCapture: Codable {
    let id: String
    let title: String
    let createdAt: Date
    var coverJPEG: Data? = nil
}

struct WidgetSnapshot: Codable {
    static let kind = "Scrollable\u{52}esurface"
    static let enabledKey = "\u{72}esurfaceWidgetEnabled"
    static let coversKey = "\u{72}esurfaceWidgetCovers"
    static let filename = "\u{72}esurface.json"

    let vaultToken: String
    let captures: [SharedCapture]
    let inboxCount: Int

    static var fallback: URL {
        #if SCROLLABLE_FIXTURE
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("Scrollable Widget", isDirectory: true)
            .appendingPathComponent(filename)
        #else
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home, isDirectory: true)
            .appendingPathComponent("Library/Application Support/Scrollable Widget", isDirectory: true)
            .appendingPathComponent(filename)
        #endif
    }

    static var groupFile: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ScrollableWidgetGroup") as? String,
              !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent(filename)
    }

    static func vaultToken(for vault: URL) -> String {
        let path = vault.standardizedFileURL.resolvingSymlinksInPath().path
        var info = stat()
        // An in-place restore can replace the database without changing the vault path.
        let database = URL(fileURLWithPath: path).appendingPathComponent("scrollable.sqlite3")
        let identity = stat(database.path, &info) == 0 ? "\(info.st_dev):\(info.st_ino)" : "unavailable"
        return SHA256.hash(data: Data("\(path)\0\(identity)".utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func read(from file: URL) throws -> Self {
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let input = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? input.close() }
        var attributes = stat()
        let limit = 512 * 1024
        guard fstat(fd, &attributes) == 0, attributes.st_mode & S_IFMT == S_IFREG,
              attributes.st_size <= limit,
              let bytes = try input.read(upToCount: limit + 1), bytes.count <= limit else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try JSONDecoder().decode(Self.self, from: bytes)
    }

    static let slotDuration: TimeInterval = 3 * 3600

    static func nextSlot(after date: Date) -> Date {
        Date(timeIntervalSince1970: (floor(date.timeIntervalSince1970 / slotDuration) + 1) * slotDuration)
    }

    func capture(at date: Date) -> SharedCapture? {
        guard !captures.isEmpty else { return nil }
        let day = Int64(floor(date.timeIntervalSince1970 / 86400))
        let slot = Int((date.timeIntervalSince1970 - Double(day) * 86400) / Self.slotDuration)
        let ordered = captures.map { capture in
            (capture, SHA256.hash(data: Data("\(day):\(capture.id)".utf8)))
        }.sorted { $0.1.lexicographicallyPrecedes($1.1) }
        return ordered[slot % ordered.count].0
    }

    func link(for capture: SharedCapture) -> URL? {
        var components = URLComponents()
        components.scheme = "scrollable"
        components.host = "widget"
        components.queryItems = [.init(name: "vault", value: vaultToken), .init(name: "id", value: capture.id)]
        return components.url
    }

    func captureID(for url: URL, controllingVault: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "scrollable", parts.host == "widget", parts.path.isEmpty,
              parts.port == nil, parts.user == nil, parts.password == nil, parts.fragment == nil,
              let items = parts.queryItems, items.count == 2,
              items.first(where: { $0.name == "vault" })?.value == vaultToken,
              vaultToken == Self.vaultToken(for: controllingVault),
              let id = items.first(where: { $0.name == "id" })?.value,
              !id.isEmpty, id.utf8.count <= 128, captures.contains(where: { $0.id == id }) else { return nil }
        return id
    }
}
