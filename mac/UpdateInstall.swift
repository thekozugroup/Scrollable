import AppKit
import Darwin
import Foundation
import Security

enum UpdateInstallFailure: LocalizedError {
    case location, archive, bundle, signature, busy, quit, launch, stillRunning
    case rollback(URL)

    var errorDescription: String? {
        switch self {
        case .location: return "Palette needs a writable local app folder to install an update."
        case .archive: return "The update archive could not be safely extracted."
        case .bundle: return "The archive does not contain a compatible Palette app matching the release version."
        case .signature: return "The Palette app or one of its components failed signature validation."
        case .busy: return "Another copy of Palette is running or installing an update."
        case .quit: return "Palette did not quit in time. The update was canceled."
        case .launch: return "The update could not start. The previous app was restored."
        case .stillRunning: return "The updated app did not finish opening or respond to a quit request."
        case .rollback(let backup):
            return "Automatic rollback failed. The previous app is at \(backup.path)."
        }
    }
}

enum UpdateInstaller {
    static let identifier = "org.thekozugroup.Scrollable"
    static let helperPath = "Contents/Helpers/scrollable-update"

    static func installedApp(_ url: URL) throws -> URL {
        guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else {
            throw UpdateInstallFailure.location
        }
        return url.resolvingSymlinksInPath()
    }

    static func staging(for app: URL) throws -> URL {
        let manager = FileManager.default
        let parent = app.deletingLastPathComponent()
        guard app.path == app.resolvingSymlinksInPath().path, app.pathExtension == "app",
              !app.pathComponents.contains("AppTranslocation"),
              manager.isWritableFile(atPath: app.path), manager.isWritableFile(atPath: parent.path),
              try parent.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal == true else {
            throw UpdateInstallFailure.location
        }
        var template = parent.appendingPathComponent(".scrollable-update.XXXXXX").path.utf8CString
        return try template.withUnsafeMutableBufferPointer { buffer in
            guard let base = buffer.baseAddress, let path = mkdtemp(base) else {
                throw UpdateInstallFailure.location
            }
            return URL(fileURLWithPath: String(cString: path), isDirectory: true)
        }
    }

    static func stagedApp(in directory: URL) -> URL {
        let app = directory.appendingPathComponent("Palette.app", isDirectory: true)
        if FileManager.default.fileExists(atPath: app.path) { return app }
        return directory.appendingPathComponent("Scrollable.app", isDirectory: true)
    }

    static func prepare(_ archive: URL, in directory: URL, current: URL, version: UpdateVersion) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        // Keep extraction inside private staging. Do not restore archive ownership or privileged mode bits.
        process.arguments = ["-xkf", archive.path, "-C", directory.path, "--no-same-owner",
                             "--no-same-permissions", "--no-mac-metadata"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateInstallFailure.archive }
        let candidate = UpdateInstaller.stagedApp(in: directory)
        try validate(candidate, replacing: current, version: version)
        // Carry forward quarantine on the installed copy and let Launch Services apply system policy.
        let installedQuarantine = try current.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties
        var staged = candidate
        if let installedQuarantine,
           try staged.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties == nil {
            var properties = URLResourceValues()
            properties.quarantineProperties = installedQuarantine
            try staged.setResourceValues(properties)
        }
        try FileManager.default.removeItem(at: archive)
    }

    static func validate(_ candidate: URL, replacing current: URL, version: UpdateVersion) throws {
        let manager = FileManager.default
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let root = try candidate.resourceValues(forKeys: keys)
        var enumerationError: Error?
        guard root.isDirectory == true, root.isSymbolicLink == false,
              let files = manager.enumerator(at: candidate, includingPropertiesForKeys: Array(keys), errorHandler: { _, error in
                  enumerationError = error
                  return false
              }) else {
            throw UpdateInstallFailure.bundle
        }
        for case let file as URL in files {
            let properties = try file.resourceValues(forKeys: keys)
            guard properties.isSymbolicLink == false,
                  properties.isRegularFile == true || properties.isDirectory == true else {
                throw UpdateInstallFailure.bundle
            }
        }
        if let enumerationError { throw enumerationError }
        guard let bundle = Bundle(url: candidate), bundle.bundleIdentifier == identifier,
              UpdateVersion.installed(in: bundle) == version,
              let executable = bundle.executableURL,
              executable.resolvingSymlinksInPath().path
                == candidate.appendingPathComponent("Contents/MacOS/Scrollable").resolvingSymlinksInPath().path,
              manager.isExecutableFile(atPath: executable.path) else {
            throw UpdateInstallFailure.bundle
        }
        #if arch(arm64)
        let architecture = NSBundleExecutableArchitectureARM64
        #else
        let architecture = NSBundleExecutableArchitectureX86_64
        #endif
        guard bundle.executableArchitectures?.contains(NSNumber(value: architecture)) == true else {
            throw UpdateInstallFailure.bundle
        }

        var installedCode: SecStaticCode?
        var candidateCode: SecStaticCode?
        var information: CFDictionary?
        guard SecStaticCodeCreateWithPath(current as CFURL, [], &installedCode) == errSecSuccess,
              let installedCode,
              SecCodeCopySigningInformation(installedCode, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &information) == errSecSuccess,
              let details = information as? [String: Any],
              let flags = details[kSecCodeInfoFlags as String] as? NSNumber,
              SecStaticCodeCreateWithPath(candidate as CFURL, [], &candidateCode) == errSecSuccess,
              let candidateCode else { throw UpdateInstallFailure.signature }

        // For ad-hoc builds the verified GitHub release digest is the trust anchor.
        var requirement: SecRequirement?
        // CS_ADHOC is defined in Mach-O's cs_blobs.h, which Swift does not import.
        let adHocFlag: UInt32 = 0x0002
        if flags.uint32Value & adHocFlag == 0 {
            guard SecCodeCopyDesignatedRequirement(installedCode, [], &requirement) == errSecSuccess,
                  requirement != nil else { throw UpdateInstallFailure.signature }
        }
        let validation = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
        guard SecStaticCodeCheckValidity(candidateCode, validation, requirement) == errSecSuccess else {
            throw UpdateInstallFailure.signature
        }
    }

    static func replace(_ app: URL, with candidate: URL, launch: () async throws -> Void) async throws {
        try swap(app, candidate)
        do {
            try await launch()
        } catch {
            if case UpdateInstallFailure.stillRunning = error { throw UpdateInstallFailure.rollback(candidate) }
            do { try swap(app, candidate) }
            catch { throw UpdateInstallFailure.rollback(candidate) }
            throw UpdateInstallFailure.launch
        }
    }

    private static func swap(_ app: URL, _ candidate: URL) throws {
        guard renamex_np(app.path, candidate.path, UInt32(RENAME_SWAP)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

#if SCROLLABLE_UPDATE_HELPER
@main
struct ScrollableUpdateHelper {
    @MainActor
    static func main() async {
        let args = CommandLine.arguments
        guard args.count == 6, let pid = pid_t(args[3]), pid > 1,
              let installed = UpdateVersion(args[4]), let version = UpdateVersion(args[5]), version > installed else { return }
        let app = URL(fileURLWithPath: args[1], isDirectory: true)
        let directory = URL(fileURLWithPath: args[2], isDirectory: true)
        guard app.path == app.resolvingSymlinksInPath().path,
              directory.path == directory.resolvingSymlinksInPath().path,
              directory.deletingLastPathComponent().path == app.deletingLastPathComponent().path,
              directory.lastPathComponent.hasPrefix(".scrollable-update."),
              let metadata = try? FileManager.default.attributesOfItem(atPath: directory.path),
              (metadata[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              (metadata[.posixPermissions] as? NSNumber)?.intValue == 0o700 else { return }

        let candidate = UpdateInstaller.stagedApp(in: directory)
        var keepBackup = false
        defer { if !keepBackup { try? FileManager.default.removeItem(at: directory) } }
        let clock = ContinuousClock()
        let quitDeadline = clock.now + .seconds(30)
        do {
            while kill(pid, 0) == 0 || errno == EPERM {
                guard clock.now < quitDeadline else { throw UpdateInstallFailure.quit }
                try await Task.sleep(for: .milliseconds(100))
            }

            // Serialize swaps even if two different running copies requested an update.
            let parent = open(app.deletingLastPathComponent().path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            guard parent >= 0 else { throw UpdateInstallFailure.location }
            defer { close(parent) }
            guard flock(parent, LOCK_EX | LOCK_NB) == 0,
                  NSRunningApplication.runningApplications(withBundleIdentifier: UpdateInstaller.identifier)
                    .allSatisfy({ $0.isTerminated }) else { throw UpdateInstallFailure.busy }
            guard let existing = Bundle(url: app), existing.bundleIdentifier == UpdateInstaller.identifier,
                  UpdateVersion.installed(in: existing) == installed else { throw UpdateInstallFailure.bundle }
            try UpdateInstaller.validate(candidate, replacing: app, version: version)
            try await UpdateInstaller.replace(app, with: candidate) {
                try await launch(app, checkingStartup: true)
            }
        } catch {
            if case UpdateInstallFailure.rollback = error { keepBackup = true }
            if !keepBackup, let existing = Bundle(url: app), existing.bundleIdentifier == UpdateInstaller.identifier,
               UpdateVersion.installed(in: existing) == installed,
               NSRunningApplication.runningApplications(withBundleIdentifier: UpdateInstaller.identifier)
                .allSatisfy({ $0.isTerminated }) {
                try? await launch(app, checkingStartup: false)
            }
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Palette Update Failed"
            alert.informativeText = error.localizedDescription
            NSApplication.shared.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @MainActor
    private static func launch(_ app: URL, checkingStartup: Bool) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.promptsUserIfNeeded = false
        let launched = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        guard checkingStartup else { return }
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(15)
        while !launched.isFinishedLaunching, !launched.isTerminated, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        if launched.isFinishedLaunching && !launched.isTerminated {
            try await Task.sleep(for: .seconds(2))
            if !launched.isTerminated { return }
        }
        if !launched.isTerminated {
            launched.terminate()
            let deadline = clock.now + .seconds(5)
            while !launched.isTerminated, clock.now < deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
            if !launched.isTerminated { throw UpdateInstallFailure.stillRunning }
        }
        throw UpdateInstallFailure.launch
    }
}
#endif
