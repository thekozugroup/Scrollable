import Darwin
import Foundation

enum WidgetSnapshotWriter {
    static func write(_ snapshot: WidgetSnapshot, to file: URL) throws {
        let directory = file.deletingLastPathComponent()
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let directoryFD = try openDirectory(directory)
        defer { close(directoryFD) }
        if directory.lastPathComponent == "Scrollable Widget" {
            guard fchmod(directoryFD, 0o700) == 0 else { throw posixError() }
        }
        let staging = ".\(UUID().uuidString)"
        let fd = openat(directoryFD, staging, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw posixError() }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer {
            try? handle.close()
            _ = unlinkat(directoryFD, staging, 0)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let bytes = try encoder.encode(snapshot)
        guard bytes.count <= 512 * 1024 else { throw CocoaError(.fileWriteOutOfSpace) }
        try handle.write(contentsOf: bytes)
        try handle.synchronize()
        guard renameat(directoryFD, staging, directoryFD, file.lastPathComponent) == 0 else { throw posixError() }
    }

    static func remove(from file: URL) throws {
        let directoryFD: Int32
        do { directoryFD = try openDirectory(file.deletingLastPathComponent()) }
        catch let error as POSIXError where error.code == .ENOENT { return }
        defer { close(directoryFD) }
        guard unlinkat(directoryFD, file.lastPathComponent, 0) == 0 || errno == ENOENT else { throw posixError() }
    }

    private static func openDirectory(_ directory: URL) throws -> Int32 {
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw posixError() }
        return fd
    }

    private static func posixError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
