import AppKit
import SwiftUI

@main
struct ScrollableApp: App {
    @StateObject private var model = LibraryModel()
    @ObservedObject private var shortcutBindings = ShortcutBindings.shared
    @AppStorage("finishedWelcome") private var finishedWelcome = false
    @State private var startedWelcome = false
    @Environment(\.openWindow) private var openWindow
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage(CaptureService.chromeCapturePreference) private var acceptChromeCapture = true
    @AppStorage(DockIcon.preference) private var dockIcon = DockIcon.blue
    @State private var appVisibility = UserDefaults.standard.string(forKey: AppVisibility.preference)
        .flatMap(AppVisibility.init(rawValue:)) ?? .dock
    @State private var showMenuInboxCount = UserDefaults.standard.object(forKey: AppVisibility.menuCountPreference) as? Bool ?? true
    @State private var showDockInboxCount = UserDefaults.standard.bool(forKey: AppVisibility.dockBadgePreference)
    @State private var captureService: CaptureService?
    @State private var sharedPDFFailure: String?
    @State private var shortcuts: CaptureShortcuts?
    @State private var globalCapture: GlobalCaptureController?
    @State private var quickSearch = QuickSearchController()
    @State private var receipt = CaptureReceiptController()
    @State private var socialCapture: SocialCapture?
    @State private var settings = SettingsWindow()
    @State private var cliReader: CLIReader?
    @State private var cliReaderLoad: Task<Void, Never>?

    private struct CLIReader: Identifiable {
        let id = UUID()
        let capture: Capture
        let model: LibraryModel
    }


    var body: some Scene {
        Window("Scrollable", id: "library") {
            Group {
                if finishedWelcome {
                    LibraryView(model: model)
                        .automaticSync(model: model)
                        .automaticBackup(model: model)
                        .frame(minWidth: 760, minHeight: 500)
                        .onAppear { model.refresh() }
                } else {
                    WelcomeView(model: model, startAtCapture: startedWelcome,
                                openCapture: { globalCapture?.show() },
                                startTutorial: { startedWelcome = true }) { finishedWelcome = true }
                        .frame(width: 820, height: 548, alignment: .top)
                        .ignoresSafeArea(.container, edges: .top)
                        .background(OnboardingLibraryBackdrop(showing: startedWelcome, model: model))
                }
            }
            .environmentObject(model)
            .background(WindowStyle(welcome: !finishedWelcome))
            .onChange(of: appearance, initial: true) { _, value in
                NSApp.appearance = value == "system" ? nil : NSAppearance(named: value == "dark" ? .darkAqua : .aqua)
            }
            .onAppear {
                let controller = receipt
                let open = openWindow
                let settings = settings
                model.openSettings = { [weak model = model, weak settings] in
                    guard let model else { return }
                    settings?.show(model: model, open: open, generalSettingsChanged: loadGeneralSettings)
                }
                model.presentCaptureReceipt = { [weak model = model] result in
                    guard let result, let model else { controller.dismiss(); return }
                    controller.show(result, model: model) {
                        open(id: "library")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                }
                recoverSharedPDFs()
                updateVisibility()
                dockIcon.apply()
                LaterNotifications.shared.attach(model: model) { openWindow(id: "library"); NSApp.activate(ignoringOtherApps: true) }
                if shortcuts == nil {
                    let capture = GlobalCaptureController(model: model, openLibrary: { showLibrary(nil) },
                                                          openQuickSearch: showQuickSearch)
                    globalCapture = capture
                    let controller = CaptureShortcuts(model: model, openCapture: capture.show,
                                                      openQuickSearch: showQuickSearch, choose: capture.choose)
                    shortcuts = controller
                    shortcutBindings.attach(controller)
                }
                CopyHintController.shared.attach(model: model)
                if captureService == nil {
                    captureService = CaptureService(model: model) {
                        openWindow(id: "library")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    NSApp.servicesProvider = captureService
                }
            }
            .onChange(of: finishedWelcome) { _, finished in if finished { recoverSharedPDFs() } }
            .onChange(of: appVisibility) { _, _ in updateVisibility() }
            .onChange(of: showDockInboxCount) { _, _ in updateDockBadge() }
            .onChange(of: model.scopeCounts["inbox"]) { _, _ in updateDockBadge() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
                updateVisibility()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
                updateVisibility(excluding: notification.object as? NSWindow)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                recoverSharedPDFs()
                if finishedWelcome { model.refresh() }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ScrollableShowLibrary"))) { _ in
                openWindow(id: "library")
                NSApp.activate(ignoringOtherApps: true)
            }
            .onOpenURL { url in
                guard url.scheme?.lowercased() == "scrollable" else { return }
                if url.host == "capture" || url.host == "social",
                   !CaptureService.allowsBrowserCapture(url, chromeEnabled: acceptChromeCapture) {
                    showSettingsFromLink(pane: "capture")
                    return
                }
                if url.host == "capture-reader" {
                    openCLIReader(url)
                } else if url.host == "open" {
                    let id = url.lastPathComponent
                    guard !id.isEmpty, id.count <= 128 else { return }
                    model.incomingID = id
                    openWindow(id: "library")
                    NSApp.activate(ignoringOtherApps: true)
                } else if url.host == "widget" {
                    guard let id = WidgetBridge.shared.captureID(for: url, vault: model.vault) else { return }
                    model.incomingID = id
                    openWindow(id: "library")
                    NSApp.activate(ignoringOtherApps: true)
                } else if url.host == "search" {
                    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value ?? ""
                    showQuickSearch(query: query)
                } else if url.host == "inbox", finishedWelcome {
                    model.incomingInbox = true
                    showLibrary(nil)
                } else if url.host == "connect-agents" {
                    showSettingsFromLink(pane: "agents")
                } else if url.host == "settings" {
                    guard url.pathComponents.count == 2 else { return }
                    let pane = url.lastPathComponent
                    showSettingsFromLink(pane: pane == "mcp" ? "agents" : pane)
                } else if url.host == "new", finishedWelcome {
                    guard let draft = CaptureService.immediateDraft(from: url) else { return }
                    model.saveFromLink(draft)
                } else if url.host == "share" {
                    guard let attachment = try? SharedAttachment.resolve(url) else { return }
                    if attachment.directPDF {
                        recoverSharedPDFs()
                        return
                    }
                    openWindow(id: "library")
                    NSApp.activate(ignoringOtherApps: true)
                    NotificationCenter.default.post(name: .init("ScrollableReviewShare"), object: nil)
                } else if url.host == "social" {
                    guard finishedWelcome, let capture = SocialCapture(route: url) else { return }
                    guard socialCapture == nil else { return }
                    socialCapture = capture
                    showLibrary(nil)
                } else if url.host == "capture" {
                    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    var draft: [String: String] = [:]
                    for entry in fields where ["url", "title", "body"].contains(entry.name) {
                        if let value = entry.value { draft[entry.name] = String(value.prefix(16_384)) }
                    }
                    if let raw = draft["url"], URL(string: raw).map(ContentExtraction.isWebURL) != true {
                        model.error = "The capture link must use HTTP or HTTPS."
                        return
                    }
                    model.incomingDraft = draft
                    openWindow(id: "library")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            .sheet(item: $cliReader) { reader in
                VStack(spacing: 0) {
                    HStack {
                        Text(reader.model.vault.lastPathComponent)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Done") { cliReader = nil }.keyboardShortcut(.cancelAction)
                    }
                    .padding(12)
                    Divider()
                    CaptureReader(item: reader.capture)
                        .environmentObject(reader.model)
                        .frame(minWidth: 640, minHeight: 420)
                }
                .frame(idealWidth: 850, idealHeight: 650)
            }
            .sheet(item: $socialCapture) { capture in
                SocialCaptureReview(capture: capture, model: model)
            }
            .alert("Shared PDF Still Pending", isPresented: Binding(
                get: { sharedPDFFailure != nil }, set: { if !$0 { sharedPDFFailure = nil } }
            )) {
                Button("Retry") { recoverSharedPDFs() }
                Button("Later", role: .cancel) {}
            } message: {
                Text(sharedPDFFailure ?? "")
            }
            .alert("Library", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("OK") { model.error = nil }
            } message: { Text(model.error ?? "") }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            LibraryNavigation()
            CommandGroup(replacing: .newItem) {
                Button("New Capture…") { showLibrary("ScrollableNewCapture") }
                    .keyboardShortcut(shortcutBindings.keyboardShortcut(for: .createCapture))
                    .disabled(!finishedWelcome)
                Button("Import Files…", action: model.importFiles)
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(!finishedWelcome)
                Button("Open Library Folder…", action: model.chooseVault)
                    .keyboardShortcut("o", modifiers: [.command, .option])
            }
            CommandGroup(after: .toolbar) {
                Button("Search Library") { showLibrary("ScrollableSearch") }
                    .keyboardShortcut(shortcutBindings.keyboardShortcut(for: .search))
                Button("Search by Meaning…") { openWindow(id: "semantic-search") }
                Button("Toggle Assistant") { showLibrary("ScrollableToggleAssistant") }
                    .keyboardShortcut(shortcutBindings.keyboardShortcut(for: .toggleAssistant)).disabled(!finishedWelcome)
                Button("Refresh Library", action: model.refresh).keyboardShortcut("r")
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { openWindow(id: "updates") }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…", action: showSettings)
                    .keyboardShortcut(",")
                Button("Safari Extension Settings…") {
                    CaptureService.openSafariExtensionSettings {
                        openWindow(id: "library")
                        model.error = CaptureService.safariSettingsHelp
                    }
                }
                Button("Connect AI Agents…") {
                    showSettings(pane: "agents")
                }
            }
        }

        Window("Scrollable Updates", id: "updates") {
            UpdateWindow()
        }
        .windowResizability(.contentSize)

        Window("Search by Meaning", id: "semantic-search") {
            SemanticSearchView(model: model).environmentObject(model)
        }
        .defaultSize(width: 620, height: 500)

        MenuBarExtra(isInserted: Binding(get: { appVisibility != .background }, set: { _ in })) {
            QuickCaptureMenu(model: model, openQuickSearch: showQuickSearch)
        } label: {
            let count = model.scopeCounts["inbox", default: 0]
            if showMenuInboxCount && count > 0 {
                Label("\(count)", systemImage: "square.stack.3d.up")
                    .accessibilityLabel("Scrollable, \(count) in Inbox")
            } else {
                Label("Scrollable", systemImage: "square.stack.3d.up").labelStyle(.iconOnly)
            }
        }
    }

    private func updateVisibility(excluding closing: NSWindow? = nil) {
        let hasWindow = NSApp.windows.contains {
            $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel)
        }
        let policy = appVisibility.activationPolicy(hasWindow: hasWindow)
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        updateDockBadge()
    }

    private func updateDockBadge() {
        let count = model.scopeCounts["inbox", default: 0]
        NSApp.dockTile.badgeLabel = showDockInboxCount && count > 0 ? String(count) : nil
    }

    private func loadGeneralSettings() {
        let defaults = UserDefaults.standard
        appVisibility = defaults.string(forKey: AppVisibility.preference).flatMap(AppVisibility.init(rawValue:)) ?? .dock
        showMenuInboxCount = defaults.object(forKey: AppVisibility.menuCountPreference) as? Bool ?? true
        showDockInboxCount = defaults.bool(forKey: AppVisibility.dockBadgePreference)
    }

    private func showSettings() {
        settings.show(model: model, open: openWindow, generalSettingsChanged: loadGeneralSettings)
    }

    private func showSettings(pane: String) {
        guard LibraryCommand.settingsSections.contains(where: { section in
            section.1.contains(where: { $0.0 == pane })
        }) else { return }
        UserDefaults.standard.set(pane, forKey: "settingsPane")
        NSApp.activate(ignoringOtherApps: true)
        showSettings()
    }

    private func showSettingsFromLink(pane: String) {
        // SwiftUI can make the Library key after delivering a URL to its scene.
        DispatchQueue.main.async { showSettings(pane: pane) }
    }

    private func openCLIReader(_ url: URL) {
        guard finishedWelcome, let request = CLIReaderRequest(url) else { return }
        showLibrary(nil)
        cliReaderLoad?.cancel()
        cliReaderLoad = Task { @MainActor in
            do {
                guard request.matchesVault() else {
                    throw LibraryFailure("The capture link’s library is unavailable or has changed.")
                }
                let data = try await VaultRPC.call("read", ["id": request.captureID], vault: request.vault)
                guard !Task.isCancelled else { return }
                guard request.matchesVault() else {
                    throw LibraryFailure("The capture link’s library changed while opening it.")
                }
                let capture = try JSONDecoder().decode(Capture.self, from: data)
                cliReader = CLIReader(capture: capture, model: LibraryModel(vault: request.vault))
            } catch {
                if !Task.isCancelled { model.error = error.localizedDescription }
            }
        }
    }

    private func recoverSharedPDFs() {
        guard finishedWelcome else { return }
        let target = model.vault, library = model.spaceDragLibrary
        let pending = SharedAttachment.pending().filter(\.directPDF)
        guard !pending.isEmpty else { return }
        Task {
            for attachment in pending {
                do {
                    guard let saved = try await attachment.savePDF(to: target),
                          saved.vault.resolvingSymlinksInPath().path == target.resolvingSymlinksInPath().path else { continue }
                    if let data = try? await VaultRPC.call("read", ["id": saved.id], vault: target) {
                        model.didCapture(data, in: target, library: library, reused: saved.reused)
                    } else if model.vault == target {
                        model.refresh()
                    }
                } catch {
                    openWindow(id: "library")
                    sharedPDFFailure = "Could not save \(attachment.file.lastPathComponent). \(error.localizedDescription)"
                }
            }
        }
    }

    private func showLibrary(_ notification: String?) {
        openWindow(id: "library")
        NSApp.activate(ignoringOtherApps: true)
        if let notification {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .init(notification), object: nil)
            }
        }
    }

    private func showQuickSearch() { showQuickSearch(query: "") }

    private func showQuickSearch(query: String) {
        quickSearch.show(model: model, query: query) { id in
            model.incomingID = id
            showLibrary(nil)
        } openLibrary: {
            showLibrary(nil)
        }
    }
}

@MainActor
private final class SettingsWindow {
    private var window: NSWindow?

    func show(model: LibraryModel, open: OpenWindowAction, generalSettingsChanged: @escaping () -> Void) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let size = NSSize(width: 660, height: 660)
        let content = ScrollableSettings(model: model, openMeaningSearch: { open(id: "semantic-search") },
                                         openUpdates: { open(id: "updates") },
                                         generalSettingsChanged: generalSettingsChanged)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = []
        hosting.safeAreaRegions = []
        // Keep SwiftUI fitting-size updates from adding title-bar height to the window.
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        window.contentView = container
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
    }
}

private struct WindowStyle: NSViewRepresentable {
    var welcome: Bool
    final class SizingView: NSView {
        var welcome: Bool?
        private var applied: Bool?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applied = nil
            scheduleSizing()
        }

        func scheduleSizing() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let window, let welcome, applied != welcome else { return }
                let wasWelcome = applied
                applied = welcome
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.styleMask.insert(.fullSizeContentView)
                if welcome {
                    window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: 820, height: 580)), display: true)
                    window.center()
                } else if wasWelcome == true || (wasWelcome == nil && abs(window.frame.width - 820) < 1) {
                    window.setContentSize(NSSize(width: 1280, height: 800))
                    window.center()
                }
            }
        }
    }

    func makeNSView(context: Context) -> SizingView { SizingView() }

    func updateNSView(_ view: SizingView, context: Context) {
        view.welcome = welcome
        view.scheduleSizing()
    }
}
