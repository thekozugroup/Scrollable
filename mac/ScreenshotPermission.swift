import AppKit
import CoreGraphics
import SwiftUI

@MainActor
final class ScreenshotPermission: NSObject, NSWindowDelegate {
    private static var pending: ScreenshotPermission?
    private let permitted: () -> Bool
    private let isActive: () -> Bool
    private var ready: (() -> Void)?
    private let onCancel: () -> Void
    private var panel: NSPanel?
    private var timer: Timer?

    init(permitted: @escaping () -> Bool, isActive: @escaping () -> Bool,
         onCancel: @escaping () -> Void, onReady: @escaping () -> Void) {
        self.permitted = permitted
        self.isActive = isActive
        self.onCancel = onCancel
        self.ready = onReady
    }

    static func run(isActive: @escaping () -> Bool = { true }, onCancel: @escaping () -> Void = {},
                    onReady: @escaping () -> Void) {
        pending?.cancel()
        let request = ScreenshotPermission(permitted: CGPreflightScreenCaptureAccess, isActive: isActive,
                                           onCancel: onCancel, onReady: onReady)
        pending = request
        request.check()
        if request.ready != nil { request.show() }
    }

    func check() {
        guard let ready else { return }
        guard isActive() else { cancel(); return }
        if permitted() {
            finish()
            ready()
        }
    }

    func cancel() {
        guard ready != nil else { return }
        finish()
        onCancel()
    }

    private func finish() {
        ready = nil
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        if Self.pending === self { Self.pending = nil }
    }

    private func show() {
        let panel = NSPanel(contentRect: .init(x: 0, y: 0, width: 360, height: 170),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Screenshot"
        panel.worksWhenModal = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: VStack(alignment: .leading, spacing: 12) {
            Text("Screenshots need screen recording").font(.headline)
            Text("Allow Scrollable under Screen & System Audio Recording in System Settings. Your region selection will then open.")
            HStack {
                Button("Cancel") { [weak self] in self?.cancel() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Check Again") { [weak self] in self?.check() }
                Button("Open Settings") { [weak self] in self?.openSettings() }
            }
        }.padding(18).frame(width: 360))
        self.panel = panel
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.check() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func openSettings() {
        guard isActive() else { cancel(); return }
        if !CGRequestScreenCaptureAccess() { Self.openSystemSettings() }
        check()
    }

    static func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    func windowWillClose(_ notification: Notification) { cancel() }
}
