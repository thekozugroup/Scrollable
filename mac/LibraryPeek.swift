import AppKit
import Carbon.HIToolbox
import SwiftUI

struct LibraryPeek: View {
    let items: [Capture]
    @Binding var selection: Capture.ID?
    let nextPage: (() -> Void)?
    let open: (Capture.ID) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let selection, let item = items.first(where: { $0.id == selection }) {
                let neighbors = ReaderNeighbors(id: selection, in: items)
                HStack {
                    Button("Close Peek", systemImage: "xmark") { self.selection = nil }
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Open Capture", systemImage: "arrow.up.right.square") { open(selection) }
                }
                .padding(12)
                Divider()
                CaptureReader(item: item, onNavigate: select, recordsOpen: false,
                              navigationItems: items, peeking: true, nextPage: nextPage)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                ScrollViewReader { scroll in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(items) { capture in
                                Button { select(capture.id) } label: {
                                    Label(capture.title.isEmpty ? "Untitled Capture" : capture.title,
                                          systemImage: "rectangle.stack")
                                        .lineLimit(1)
                                        .frame(width: 140, alignment: .leading)
                                        .padding(8)
                                        .background(capture.id == selection ? Color.accentColor.opacity(0.18) : .clear,
                                                    in: RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("peek-filmstrip-\(capture.id)")
                                .accessibilityAddTraits(capture.id == selection ? .isSelected : [])
                                .id(capture.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selection, initial: true) { _, id in scroll.scrollTo(id, anchor: .center) }
                }
                .frame(height: 56)
                .background {
                    PeekKeyboardInput { key in
                        switch key {
                        case .leftArrow: if let previous = neighbors.previous { select(previous) }
                        case .rightArrow:
                            if let next = neighbors.next { select(next) } else { nextPage?() }
                        case .space, .escape: self.selection = nil
                        case .return: open(selection)
                        default: break
                        }
                    }
                }
            }
        }
        .frame(width: 660, height: 472)
        .onChange(of: items.map(\.id)) { _, ids in
            if let selection, !ids.contains(selection) { self.selection = nil }
        }
    }

    private func select(_ id: Capture.ID) {
        selection = id
    }
}

private struct PeekKeyboardInput: NSViewRepresentable {
    let press: (KeyEquivalent) -> Void

    func makeNSView(context: Context) -> KeyScope { KeyScope() }
    func updateNSView(_ view: KeyScope, context: Context) { view.press = press }

    static func dismantleNSView(_ view: KeyScope, coordinator: ()) {
        view.stopMonitoring()
    }

    final class KeyScope: NSView {
        var press: ((KeyEquivalent) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window == window,
                      event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return event }
                switch event.keyCode {
                case UInt16(kVK_LeftArrow): press?(.leftArrow)
                case UInt16(kVK_RightArrow): press?(.rightArrow)
                case UInt16(kVK_Space): if !event.isARepeat { press?(.space) }
                case UInt16(kVK_Escape): if !event.isARepeat { press?(.escape) }
                case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter): if !event.isARepeat { press?(.return) }
                default: return event
                }
                return nil
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
