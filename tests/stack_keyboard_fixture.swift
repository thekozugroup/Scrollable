import AppKit
import SwiftUI

@main
enum StackKeyboardFixture {
    @MainActor static func main() {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let host = NSHostingView(rootView: LibraryView(model: LibraryModel()))
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 820, height: 580),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        precondition(!panel.isVisible && !panel.isKeyWindow)
        let members = ["first", "second", "third"]
        precondition(StackKeyboardNavigation.next(in: members, current: "first", step: 1) == "second")
        precondition(StackKeyboardNavigation.next(in: members, current: "second", step: -1) == "first")
        precondition(StackKeyboardNavigation.next(in: members, current: "first", step: -1) == "first")
        precondition(StackKeyboardNavigation.next(in: members, current: "third", step: 1) == "third")
        precondition(StackKeyboardNavigation.next(in: [], current: "missing", step: 1) == nil)
        panel.contentView = nil
        print("Stack member keyboard navigation boundaries passed")
    }
}
