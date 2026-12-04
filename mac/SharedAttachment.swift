import Foundation
import Darwin

/// The extension's sandbox exception covers only this inbox.
struct SharedAttachment {
    static let byteLimit = 256 * 1024 * 1024
    static let folder = "Library/Application Support/Scrollable Share Inbox"

    let id: UUID
    let file: URL
    var directPDF = false
    private static let directMarker = ".direct-pdf"

    static var inbox: URL {
        // The sandbox may redirect NSHomeDirectory to the extension container.
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent(folder, isDirectory: true)
    }

    var directory: URL { file.deletingLastPathComponent() }

    var launchURL: URL {
        URL(string: "scrollable://share/\(id.uuidString)")!
    }

    static func stage(_ source: URL, name: String? = nil, directPDF: Bool = false, in inbox: URL = inbox) throws -> Self {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        guard source.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let fd = open(source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        let input = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? input.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw CocoaError(.fileReadUnknown)
        }
        guard info.st_size <= byteLimit else { throw CocoaError(.fileWriteOutOfSpace) }

        let manager = FileManager.default
        try manager.createDirectory(at: inbox, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try validate(inbox, key: .isDirectoryKey)
        let id = UUID()
        let directory = inbox.appendingPathComponent(".\(id.uuidString)", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let filename = name ?? source.lastPathComponent
            let safeName = filename.isEmpty || filename == "." || filename == ".."
                || filename.hasPrefix(".") || filename.contains("/") || filename.contains("\0")
                || filename.utf8.count > 240 ? "Attachment" : filename
            let target = directory.appendingPathComponent(safeName)
            let out = open(target.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard out >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
            let output = FileHandle(fileDescriptor: out, closeOnDealloc: true)
            defer { try? output.close() }
            var count = 0
            while let chunk = try input.read(upToCount: 1024 * 1024), !chunk.isEmpty {
                count += chunk.count
                guard count <= byteLimit else { throw CocoaError(.fileWriteOutOfSpace) }
                try output.write(contentsOf: chunk)
            }
            try output.synchronize()
            let direct = directPDF && isPDF(target)
            if direct { try Data().write(to: directory.appendingPathComponent(directMarker)) }
            return Self(id: id, file: target, directPDF: direct)
        } catch {
            try? manager.removeItem(at: directory)
            throw error
        }
    }

    func publish() throws -> Self {
        guard directory.lastPathComponent == ".\(id.uuidString)" else { return self }
        let destination = directory.deletingLastPathComponent().appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.moveItem(at: directory, to: destination)
        return Self(id: id, file: destination.appendingPathComponent(file.lastPathComponent), directPDF: directPDF)
    }

    static func resolve(_ url: URL, in inbox: URL = inbox) throws -> Self {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "scrollable", parts.host == "share", parts.port == nil,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              let id = UUID(uuidString: url.lastPathComponent),
              parts.percentEncodedPath == "/\(url.lastPathComponent)" else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        return try resolve(id, in: inbox)
    }

    static func resolve(_ id: UUID, in inbox: URL = inbox) throws -> Self {
        try validate(inbox, key: .isDirectoryKey)
        let directory = inbox.appendingPathComponent(id.uuidString, isDirectory: true)
        try validate(directory, key: .isDirectoryKey)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                               options: .skipsHiddenFiles)
        guard files.count == 1, let file = files.first else { throw CocoaError(.fileReadCorruptFile) }
        try validate(file, key: .isRegularFileKey)
        let marker = directory.appendingPathComponent(directMarker)
        let direct = (try? validate(marker, key: .isRegularFileKey)) != nil
        return Self(id: id, file: file, directPDF: direct)
    }

    static func next(in inbox: URL = inbox) -> Self? {
        pending(in: inbox).first { !$0.directPDF }
    }

    static func pending(in inbox: URL = inbox) -> [Self] {
        guard (try? validate(inbox, key: .isDirectoryKey)) != nil else { return [] }
        let entries = (try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: [.creationDateKey],
                                                                   options: .skipsHiddenFiles)) ?? []
        let ranked = entries.map { entry in
            (entry, (try? entry.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast)
        }.sorted { $0.1 < $1.1 }
        return ranked.compactMap { entry, _ in
            guard let id = UUID(uuidString: entry.lastPathComponent) else { return nil }
            return try? resolve(id, in: inbox)
        }
    }

    static func isPDF(_ file: URL) -> Bool {
        guard file.pathExtension.lowercased() == "pdf",
              let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 5)) == Data("%PDF-".utf8)
    }

    func discard() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private static func validate(_ url: URL, key: URLResourceKey) throws {
        let values = try url.resourceValues(forKeys: [key, .isSymbolicLinkKey])
        guard values.isSymbolicLink == false,
              (key == .isDirectoryKey ? values.isDirectory : values.isRegularFile) == true else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }
}
