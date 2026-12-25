import AppKit
import CoreGraphics
import SwiftUI

@MainActor
struct WelcomeView: View {
    @ObservedObject var model: LibraryModel
    let onComplete: () -> Void

    struct ScreenAccess {
        var preflight: () -> Bool
        var request: () -> Bool
        var announce: (String) -> Void

        @MainActor static let system = Self(
            preflight: CGPreflightScreenCaptureAccess,
            request: CGRequestScreenCaptureAccess,
            announce: { message in
                NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested,
                                     userInfo: [.announcement: message,
                                                .priority: NSAccessibilityPriorityLevel.medium.rawValue])
            }
        )
    }

    private enum Step {
        case welcome, screenCapture, finish

        var icon: String? {
            switch self {
            case .welcome: return nil
            case .screenCapture: return "viewfinder.circle"
            case .finish: return "folder.fill"
            }
        }
    }

    @State private var step: Step
    private let screenAccess: ScreenAccess

    init(model: LibraryModel, startAtFinish: Bool = false,
         screenAccess: ScreenAccess? = nil,
         onComplete: @escaping () -> Void) {
        self.model = model
        self.screenAccess = screenAccess ?? .system
        self.onComplete = onComplete
        _step = State(initialValue: startAtFinish ? .finish : .welcome)
    }
    @State private var screenCaptureAllowed = false
    @State private var requestedScreenCapture = false
    @State private var selectedVault: URL?
    @State private var opening = false
    @State private var error: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var vault: URL { selectedVault ?? model.vault }
    private var previewSurface: Color {
        colorScheme == .dark ? Color(nsColor: .underPageBackgroundColor) : Color(white: 237.0 / 255)
    }
    private var railSurface: Color {
        colorScheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(white: 246.0 / 255)
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                previewSurface
                preview
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, step == .finish ? 62 : 0)
            }
            .frame(width: 529)
            .overlay(alignment: .trailing) { Divider() }

            VStack(alignment: .leading, spacing: 0) {
                if let icon = step.icon {
                    Group {
                        if step == .finish {
                            Image(systemName: icon)
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10))
                        } else {
                            Image(systemName: icon)
                                .font(.system(size: 26, weight: .medium))
                                .foregroundStyle(Color.secondary)
                                .frame(height: 32)
                        }
                    }
                    .accessibilityHidden(true)
                    .padding(.bottom, 24)
                }
                intro
                Spacer(minLength: 18)
                controls
            }
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 28)
            .padding(.top, step == .welcome ? 48 : 52)
            .padding(.bottom, step == .finish ? 68 : 28)
            .frame(width: 291)
            .background(railSurface)
        }
        .frame(width: 820, height: 580)
        .disabled(opening)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if step == .screenCapture { updateScreenAccess(screenAccess.preflight()) }
        }
    }

    @ViewBuilder
    private var intro: some View {
        switch step {
        case .welcome:
            Text("Welcome to")
            heading("Palette", size: 22).padding(.top, 5)
            detail("Save images, links, and notes. Find related designs and group them into spaces.")
        case .screenCapture:
            heading(screenCaptureAllowed ? "Screen capture is on" : "Set up screen capture", size: 19)
            detail(screenCaptureAllowed
                   ? "You can save screenshots and recordings from anywhere now."
                   : "Allow screen recording to capture screenshots from other apps. You can set this up later.")
        case .finish:
            heading("Open your library", size: 19)
            detail("Use the folder shown here or choose another folder for your captures.")
        }
    }

    private func detail(_ message: String) -> some View {
        Text(message).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
    }

    private var screenAccessStatus: String {
        screenCaptureAllowed ? "Screen recording allowed" : "Screen recording access is off"
    }

    private func updateScreenAccess(_ allowed: Bool) {
        guard screenCaptureAllowed != allowed else { return }
        screenCaptureAllowed = allowed
        screenAccess.announce(screenAccessStatus)
    }

    private var controls: some View {
        VStack(spacing: 9) {
            if let error {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            switch step {
            case .welcome:
                Text("Setup takes about a minute.")
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 7)
                action("Get started", primary: true) {
                    screenCaptureAllowed = screenAccess.preflight()
                    step = .screenCapture
                }
                    .keyboardShortcut(.defaultAction)
            case .screenCapture:
                Text("Change it any time in System Settings, under Privacy & Security.")
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !screenCaptureAllowed {
                    if requestedScreenCapture {
                        Text("Access is still off. You may need to quit and reopen Palette after enabling it.")
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        action("Open System Settings", primary: false, perform: ScreenshotPermission.openSystemSettings)
                    } else {
                        action("Request screen access", primary: false) {
                            requestedScreenCapture = true
                            updateScreenAccess(screenAccess.request())
                        }
                    }
                }
                action(screenCaptureAllowed ? "Continue" : "Continue without access", primary: true) { step = .finish }
                    .keyboardShortcut(.defaultAction)
            case .finish:
                Text("You can switch libraries later in Settings.")
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 6)
                action("Change folder…", primary: false, perform: chooseFolder)
                action(opening ? "Opening…" : "Open library", primary: true, perform: openLibrary)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch step {
        case .welcome:
            illustration.accessibilityHidden(true)
        case .screenCapture:
            screenCapturePreview
        case .finish:
            finishPreview
        }
    }

    private var screenCapturePreview: some View {
        VStack(spacing: 16) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach([56.0, 68, 80, 48, 60], id: \.self) { width in
                        Capsule()
                            .fill(width == 80 ? Color.accentColor.opacity(0.28) : Color.primary.opacity(0.06))
                            .frame(width: width, height: width == 80 ? 18 : 8)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 40)
                .padding(.horizontal, 12)
                .frame(width: 103, alignment: .leading)
                .background(Color.primary.opacity(0.04))
                Divider()
                VStack(alignment: .leading, spacing: 16) {
                    Capsule().fill(Color.primary.opacity(0.06)).frame(width: 146, height: 8)
                    HStack(spacing: 9) {
                        Image(nsImage: DockIcon.brand)
                            .resizable()
                            .frame(width: 24, height: 24)
                        Text("Palette").fontWeight(.semibold)
                        Spacer()
                        Capsule()
                            .fill(screenCaptureAllowed ? Color.accentColor : Color.secondary.opacity(0.35))
                            .frame(width: 34, height: 20)
                            .overlay(alignment: screenCaptureAllowed ? .trailing : .leading) {
                                Circle().fill(.white).frame(width: 16, height: 16).padding(.horizontal, 2)
                            }
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(.background, in: RoundedRectangle(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary) }
                    RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)).frame(height: 44)
                    Spacer(minLength: 0)
                }
                .padding(16)
            }
            .frame(width: 380, height: 240)
            .background(railSurface, in: RoundedRectangle(cornerRadius: 20))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.quaternary) }
            .accessibilityHidden(true)

            HStack(spacing: 5) {
                Circle().fill(screenCaptureAllowed ? Color.green : Color.secondary)
                    .frame(width: 7, height: 7).accessibilityHidden(true)
                Text(screenCaptureAllowed ? "Turned on" : "Turned off").foregroundStyle(.secondary)
            }
            .font(.system(size: 12))
            .accessibilityLabel(screenAccessStatus)
        }
    }

    private var finishPreview: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Label("Your library", systemImage: "square.stack.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Spacer(minLength: 8)
                Text("Library on this Mac")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(vault.path(percentEncoded: false))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            .padding(18)
            .frame(width: 340, height: 176, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.08)) }
            VStack(alignment: .leading, spacing: 12) {
                Label("Save notes, links, and files", systemImage: "square.and.pencil")
                Label("Search your local library", systemImage: "magnifyingglass")
                Label("Connect your agents through MCP", systemImage: "link")
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.leading, 10)
        }
        .frame(width: 340)
    }

    private var illustration: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let starts: [Double] = [-35, -70, -84, -50]
                let heights: [[Double]] = [[172, 170, 130, 175], [170, 130, 210, 170],
                                           [140, 200, 150, 170], [190, 150, 180, 150]]
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                for (column, rows) in heights.enumerated() {
                    let drift = sin(time * 0.23 + Double(column)) * 12
                    var top = starts[column] + drift
                    for (row, height) in rows.enumerated() {
                        let x = (size.width - 708) / 2 + Double(column) * 180
                        let tile = Path(roundedRect: CGRect(x: x, y: top, width: 168, height: height), cornerRadius: 12)
                        let bright = (column + row).isMultiple(of: 2)
                        let fill = colorScheme == .dark
                            ? Color.white.opacity(bright ? 0.04 : 0.10)
                            : Color(white: bright ? 223.0 / 255 : 244.0 / 255)
                        context.fill(tile, with: .color(fill))
                        context.stroke(tile, with: .color(.primary.opacity(0.12)), lineWidth: 0.5)
                        top += height + 12
                    }
                }
            }
        }
        .overlay {
            Image(nsImage: DockIcon.brand)
                .resizable()
                .scaledToFit()
                .frame(width: 84, height: 84)
        }
        .clipped()
    }

    private func heading(_ title: String, size: CGFloat) -> some View {
        Text(title)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.primary)
            .accessibilityAddTraits(.isHeader)
    }

    private func action(_ title: String, primary: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(primary ? Color(nsColor: .windowBackgroundColor) : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    primary ? (colorScheme == .dark ? Color.primary : Color(white: 0.17)) : Color(nsColor: .controlBackgroundColor),
                    in: Capsule()
                )
                .overlay { Capsule().strokeBorder(.primary.opacity(0.12)) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            selectedVault = url
            error = nil
        }
    }

    private func openLibrary() {
        guard !opening else { return }
        let target = vault
        let library = model.spaceDragLibrary
        opening = true
        error = nil
        Task {
            defer { opening = false }
            do {
                let opened = try await WelcomeLibraryOpening.open(
                    target, model: model, from: library, onComplete: onComplete
                )
                if !opened {
                    selectedVault = nil
                    self.error = "The active library changed. Review the folder and try again."
                }
            } catch {
                step = .finish
                self.error = "Couldn’t open the library. \(error.localizedDescription)"
            }
        }
    }
}

@MainActor
enum WelcomeLibraryOpening {
    @discardableResult
    static func open(
        _ target: URL, model: LibraryModel, from library: UUID,
        validate: (URL) async throws -> Void = { url in
            _ = try await VaultRPC.call("list", ["limit": 1], vault: url)
        },
        onComplete: () -> Void
    ) async throws -> Bool {
        guard library == model.spaceDragLibrary else { return false }
        do {
            try await validate(target)
        } catch {
            guard library == model.spaceDragLibrary else { return false }
            throw error
        }
        guard library == model.spaceDragLibrary else { return false }
        let receipt = target.standardizedFileURL.path == model.vault.standardizedFileURL.path
            ? model.incomingReceipt : nil
        try model.switchVault(target)
        if let receipt, receipt.library == library {
            model.incomingReceipt = ReceiptSelection(ids: receipt.ids, library: model.spaceDragLibrary,
                                                     destination: receipt.destination, space: receipt.space)
        }
        onComplete()
        return true
    }
}
