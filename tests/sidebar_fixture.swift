import AppKit
import SwiftUI

@main
enum SidebarFixture {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let rect = CGRect(x: 0, y: 0, width: 1160, height: 690)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        let model = LibraryModel()
        model.chat.draft = "Unsent"
        model.chat.libraryWindowOpen = false
        precondition(model.libraryChangeBlocker != nil && model.chat.draft == "Unsent")
        let previous = model.vault
        do {
            try model.switchVault(previous.appendingPathComponent("Other"))
            preconditionFailure("Switching should preserve the draft in its original library.")
        } catch {
            precondition(model.vault == previous && model.chat.draft == "Unsent")
        }
        model.chat.draft = ""
        precondition(model.libraryChangeBlocker == nil)
        let suite = "PaletteTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let body = LibraryView(model: model, inspectorVisible: true).environmentObject(model).defaultAppStorage(defaults)
        let host = NSHostingView(rootView: body)
        host.sizingOptions = []
        host.frame = rect
        panel.contentView = host
        defer { panel.contentView = nil }
        host.layoutSubtreeIfNeeded()
        precondition(!panel.isVisible && !panel.isKeyWindow)
        var panels = [CGRect]()
        func collect(_ view: NSView) {
            if let effect = view as? NSVisualEffectView, effect.material == .sidebar {
                precondition(effect.blendingMode == .behindWindow && effect.state == .followsWindowActiveState)
                panels.append(effect.convert(effect.bounds, to: host))
            }
            view.subviews.forEach(collect)
        }
        collect(host)
        let workspace = NSWorkspace.shared
        if workspace.accessibilityDisplayShouldReduceTransparency || workspace.accessibilityDisplayShouldIncreaseContrast {
            precondition(panels.isEmpty)
        } else {
            precondition(panels.count == 2 && panels.allSatisfy { $0.height == host.bounds.height })
            precondition(panels.contains { $0.minX == 0 } && panels.contains { $0.maxX == host.bounds.maxX })
        }
        print("Full-height sidebars respect display accessibility settings.")
    }
}
