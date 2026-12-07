import AppKit
import SwiftUI

/// Gives the setup window a Library backdrop without handing pending actions to two Library views.
struct OnboardingLibraryBackdrop: NSViewRepresentable {
    let showing: Bool
    let model: LibraryModel

    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ view: Anchor, context: Context) {
        view.model = showing ? model : nil
        view.updateBackdrop()
    }

    static func dismantleNSView(_ view: Anchor, coordinator: ()) {
        view.model = nil
        view.updateBackdrop()
    }

    final class Anchor: NSView {
        var model: LibraryModel?
        private(set) var backdrop: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateBackdrop()
        }

        func updateBackdrop() {
            if let backdrop, model == nil || backdrop.parent != window {
                backdrop.parent?.removeChildWindow(backdrop)
                backdrop.close()
                self.backdrop = nil
            }
            guard backdrop == nil, let window, let model else { return }
            let visible = window.screen?.visibleFrame ?? window.frame.insetBy(dx: -230, dy: -110)
            let size = NSSize(width: min(1280, visible.width), height: min(800, visible.height))
            let frame = NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                               width: size.width, height: size.height)
            let library = LibraryWindow(contentRect: frame, styleMask: [.titled, .fullSizeContentView],
                                        backing: .buffered, defer: true)
            library.title = "Scrollable Library"
            library.titleVisibility = .hidden
            library.titlebarAppearsTransparent = true
            library.isReleasedWhenClosed = false
            library.ignoresMouseEvents = true
            library.contentView = NSHostingView(rootView: LibraryView(model: model, inspectorVisible: false,
                                                                       onboardingPreview: true)
                .environmentObject(model))
            window.addChildWindow(library, ordered: .below)
            backdrop = library
        }
    }

    private final class LibraryWindow: NSWindow {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }
}
