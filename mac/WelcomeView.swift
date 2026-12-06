import AppKit
import CoreGraphics
import SwiftUI

@MainActor
struct WelcomeView: View {
    @ObservedObject var model: LibraryModel
    let openCapture: () -> Void
    let startTutorial: () -> Void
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
        case welcome, capture, screenCapture, ai, community, location, finish

        var icon: String? {
            switch self {
            case .welcome: return nil
            case .capture: return "keyboard"
            case .screenCapture: return "viewfinder.circle"
            case .ai: return "sparkles"
            case .community: return "bubble.left.and.bubble.right.fill"
            case .location: return "folder"
            case .finish: return "folder.fill"
            }
        }
    }

    enum CaptureLesson: String, CaseIterable {
        case shortcut = "Shortcut", copy = "Copy and keep", drop = "Drag and drop"
        case safari = "Safari", chrome = "Chrome", phone = "iPhone and iPad"

        var adjacent: (previous: Self?, next: Self?) {
            let lessons = Self.allCases
            let index = lessons.firstIndex(of: self)!
            return (index > 0 ? lessons[index - 1] : nil,
                    index + 1 < lessons.count ? lessons[index + 1] : nil)
        }

        var accessibilityPageLabel: String {
            let lessons = Self.allCases
            return "\(rawValue), page \(lessons.firstIndex(of: self)! + 1) of \(lessons.count)"
        }

        var icon: String {
            switch self {
            case .shortcut: return "keyboard"
            case .copy: return "doc.on.clipboard"
            case .drop: return "hand.draw"
            case .safari: return "safari"
            case .chrome: return "globe"
            case .phone: return "iphone.and.ipad"
            }
        }

        var instructions: String {
            switch self {
            case .shortcut: return "Capture what's in front of you, from any app."
            case .copy: return "Copy something in another app. Use the copy hint to keep it in your Inbox."
            case .drop: return "Drag a file, link, or selection of text into your Library."
            case .safari: return "Enable Save to Scrollable in Safari’s Extensions settings to capture the current page."
            case .chrome: return "Load the Scrollable extension in Chrome to capture pages from its toolbar."
            case .phone: return "AirDrop a file to this Mac, then drag it into your Library."
            }
        }
    }

    @State private var step: Step
    private let screenAccess: ScreenAccess

    init(model: LibraryModel, startAtFinish: Bool = false, startAtCapture: Bool = false,
         openCapture: @escaping () -> Void = {}, startTutorial: @escaping () -> Void = {},
         screenAccess: ScreenAccess? = nil,
         onComplete: @escaping () -> Void) {
        self.model = model
        self.openCapture = openCapture
        self.startTutorial = startTutorial
        self.screenAccess = screenAccess ?? .system
        self.onComplete = onComplete
        _step = State(initialValue: startAtFinish ? .finish : (startAtCapture ? .capture : .welcome))
    }
    @State private var lesson: CaptureLesson = .shortcut
    @ObservedObject private var shortcuts = ShortcutBindings.shared
    @FocusState private var focusedLesson: CaptureLesson?
    @State private var shortcutReceived = false
    @State private var showingCopyLessonHint = false
    @State private var screenCaptureAllowed = false
    @State private var requestedScreenCapture = false
    @State private var selectedVault: URL?
    @State private var opening = false
    @State private var error: String?
    @State private var setupProvider: AIProvider?
    @State private var setupModel = ""
    @State private var setupCredential = ""
    @State private var providerConnecting = false
    @State private var providerError: String?
    @AppStorage("assistant.provider") private var activeProvider = AIProvider.openAI
    @AppStorage("assistant.model") private var activeProviderModel = ""
    @AppStorage("assistant.providerConfigurations") private var providerConfigurations = Data()
    @AppStorage("assistant.providerModels") private var providerModels = Data()
    @AppStorage("assistant.enabled") private var assistantEnabled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    private static let communityURL = URL(string: "https://github.com/thekozugroup/Scrollable/issues")!
    private static let updatesURL = URL(string: "https://github.com/thekozugroup/Scrollable/releases")!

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
                                .font(.system(size: step == .capture ? 22 : 26, weight: .medium))
                                .foregroundStyle(step == .community ? Color.indigo : Color.secondary)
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
        .frame(width: 820, height: step == .community ? 580 : nil)
        .disabled(opening)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if step == .screenCapture { updateScreenAccess(screenAccess.preflight()) }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ScrollableGlobalCapture"))) { _ in
            if step == .capture, lesson == .shortcut { shortcutReceived = true }
        }
    }

    @ViewBuilder
    private var intro: some View {
        switch step {
        case .welcome:
            Text("Welcome to")
            heading("Scrollable", size: 22).padding(.top, 5)
            detail("Save what inspires you. Scrollable brings it back when it matters.")
        case .capture:
            heading("Capture from anywhere", size: 19)
            detail("Pick whatever's handy. It all lands in your Inbox.")
        case .screenCapture:
            heading(screenCaptureAllowed ? "Screen capture is on" : "Set up screen capture", size: 19)
            detail(screenCaptureAllowed
                   ? "You can save screenshots and recordings from anywhere now."
                   : "Allow screen recording to capture screenshots from other apps. You can set this up later.")
        case .ai:
            heading("Connect AI", size: 19)
            detail("Optional. Powers suggestions and the Assistant (⌘J). Your key stays in Keychain.")
        case .community:
            heading("Join the community", size: 19)
            detail("Get help, share ideas, and shape what we build next.")
        case .location:
            heading("Choose a library folder", size: 19)
            detail("Scrollable stores your captures in this folder on your Mac.")
        case .finish:
            heading("Open your library", size: 19)
            detail("Open your local library and start with a note, a link, or a file.")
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
                    step = .capture
                    startTutorial()
                }
                    .keyboardShortcut(.defaultAction)
            case .capture:
                Text("Try one now. It becomes your first capture.")
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                LaunchAtLoginControl(onboarding: true)
                action("Skip", primary: false, perform: openLibrary)
                action("Next", primary: true) {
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
                        Text("Access is still off. You may need to quit and reopen Scrollable after enabling it.")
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
                action(screenCaptureAllowed ? "Continue" : "Continue without access", primary: true) { step = .ai }
                    .keyboardShortcut(.defaultAction)
            case .ai:
                Text(providerError ?? "Text from the captures you ask about goes to the provider you pick. Ollama runs on this Mac.")
                    .font(.system(size: 12))
                    .foregroundStyle(providerError == nil ? Color.secondary : Color.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                action("Continue without AI", primary: false) { finishProviderSetup() }
                    .disabled(providerConnecting)
                action(providerConnecting ? "Verifying…" : "Connect and verify", primary: true, perform: connectProvider)
                    .disabled(!canConnectProvider)
                    .keyboardShortcut(.defaultAction)
            case .community:
                Text("Updates, tips and answers, straight from the team.")
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 7)
                action("Skip", primary: false) { step = .location }
                    .keyboardShortcut(.defaultAction)
                action("Open community", primary: true) {
                    openURL(Self.communityURL)
                    step = .location
                }
            case .location:
                action("Choose folder…", primary: false, perform: chooseFolder)
                action("Continue", primary: true) { step = .finish }
                    .keyboardShortcut(.defaultAction)
            case .finish:
                Text("Your captures stay in the folder you chose. You can change it later in settings.")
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
        case .capture:
            captureTutorial
        case .screenCapture:
            screenCapturePreview
        case .ai:
            OnboardingProviderPicker(provider: Binding(get: { setupProvider }, set: { selectProvider($0) }),
                                     model: $setupModel, credential: $setupCredential, connecting: providerConnecting)
        case .community:
            VStack(spacing: 8) {
                communityLink("Scrollable community", action: "Open", icon: "bubble.left.and.bubble.right.fill",
                              color: .indigo, url: Self.communityURL)
                communityLink("Follow updates", action: "View", icon: "bell", color: .primary, url: Self.updatesURL)
            }
            .frame(width: 400)
        case .finish:
            finishPreview
        case .location:
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 44, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("Local library").font(.title2.weight(.semibold))
                Text(vault.path(percentEncoded: false))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(5)
                    .truncationMode(.middle)
            }
            .padding(26)
            .frame(width: 376, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private func communityLink(_ title: String, action: String, icon: String, color: Color, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(color)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 15, weight: .medium))
                Spacer()
                Text(action).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .frame(height: 56)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.09)) }
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var verifiedProviders: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: providerConfigurations)) ?? [:]
    }

    private var canConnectProvider: Bool {
        guard let setupProvider, !providerConnecting,
              !setupModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return !setupProvider.requiresKey || !setupCredential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func selectProvider(_ provider: AIProvider?) {
        guard provider != setupProvider else { return }
        setupProvider = provider
        setupCredential = ""
        providerError = nil
        setupModel = provider.map {
            AIProviderModels(data: providerModels).model(for: $0, active: activeProvider,
                                                         activeModel: activeProviderModel, verified: verifiedProviders)
        } ?? ""
    }

    private func connectProvider() {
        guard let provider = setupProvider, canConnectProvider else { return }
        let model = setupModel.trimmingCharacters(in: .whitespacesAndNewlines)
        providerConnecting = true
        providerError = nil
        Task {
            defer { providerConnecting = false }
            do {
                try await provider.connect(model: model, credential: setupCredential)
                var configurations = verifiedProviders
                configurations[provider.rawValue] = model
                providerConfigurations = (try? JSONEncoder().encode(configurations)) ?? providerConfigurations
                var models = AIProviderModels(data: providerModels)
                models.values[activeProvider.rawValue] = activeProviderModel
                models.values[provider.rawValue] = model
                providerModels = models.data
                activeProvider = provider
                activeProviderModel = model
                assistantEnabled = true
                finishProviderSetup()
            } catch {
                providerError = "Could not connect. Check the model, key, and connection."
            }
        }
    }

    private func finishProviderSetup() {
        setupCredential = ""
        step = .community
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
                        Text("Scrollable").fontWeight(.semibold)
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
                Label("Connect AI when you choose", systemImage: "sparkles")
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.leading, 10)
        }
        .frame(width: 340)
    }

    private var captureTutorial: some View {
        let neighbors = lesson.adjacent
        return ZStack {
            lessonCard(lesson, interactive: true)
            if let next = neighbors.next {
                lessonCard(next, interactive: false)
                    .scaleEffect(0.92)
                    .offset(x: 305)
                    .opacity(0.45)
                    .accessibilityHidden(true)
                    .onTapGesture { showLesson(next) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            HStack(spacing: 0) {
                ForEach(CaptureLesson.allCases, id: \.self) { option in
                    Button { showLesson(option) } label: {
                        Circle().fill(option == lesson ? Color.primary : Color.secondary.opacity(0.45))
                            .frame(width: 4, height: 4)
                            .frame(width: 12, height: 25)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable()
                    .focused($focusedLesson, equals: option)
                    .onKeyPress(.leftArrow) {
                        if let previous = option.adjacent.previous { showLesson(previous) }
                        return .handled
                    }
                    .onKeyPress(.rightArrow) {
                        if let next = option.adjacent.next { showLesson(next) }
                        return .handled
                    }
                    .help(option.rawValue)
                    .accessibilityLabel(option.accessibilityPageLabel)
                    .accessibilityAddTraits(option == lesson ? .isSelected : [])
                }
            }
            .padding(.bottom, 16)
            .onAppear { focusedLesson = lesson }
        }
        .clipped()
    }

    private func showLesson(_ next: CaptureLesson) {
        if lesson != next { showingCopyLessonHint = false }
        lesson = next
        focusedLesson = next
    }

    private func lessonCard(_ option: CaptureLesson, interactive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if option == .shortcut, let shortcut = shortcuts.binding(for: .quickCapture),
                   shortcuts.failures[.quickCapture] == nil {
                    HStack(spacing: 10) {
                        ForEach(Array(shortcut.keycaps.enumerated()), id: \.offset) { _, key in
                            Text(key).font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(colorScheme == .dark ? Color.primary : Color(white: 0.14))
                                .frame(width: 56, height: 56)
                                .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor.opacity(0.15), lineWidth: 0.5) }
                        }
                    }
                    .offset(y: 20)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(shortcut.label)
                } else {
                    Image(systemName: option.icon).font(.system(size: 48, weight: .light))
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 167)
            .foregroundStyle(Color.accentColor)
            .background(Color.primary.opacity(0.10))
            VStack(alignment: .leading, spacing: 6) {
                Text(option.rawValue).font(.headline)
                Text(option == .copy && interactive && showingCopyLessonHint
                     ? "Turn on Show copy hint in Settings → Capture."
                     : option.instructions)
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if option == .shortcut && interactive && shortcutReceived {
                    Label("Shortcut received", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if option == .shortcut {
                    action("Try it", primary: true, height: 32, perform: openCapture)
                        .disabled(!interactive)
                } else if option == .copy {
                    action(showingCopyLessonHint && interactive ? "Hide hint" : "Show a hint",
                           primary: false, height: 36) { showingCopyLessonHint.toggle() }
                        .disabled(!interactive)
                }
            }
            .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 290, height: 329)
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.quaternary) }
        .shadow(color: .black.opacity(0.08), radius: 18, y: 10)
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

    private func action(_ title: String, primary: Bool, height: CGFloat = 38, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(primary ? Color(nsColor: .windowBackgroundColor) : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: height)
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
