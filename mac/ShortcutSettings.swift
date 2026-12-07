import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutSettings: View {
    @ObservedObject var shortcuts: ShortcutBindings
    @Environment(\.colorScheme) private var colorScheme
    @State private var editingAction: ShortcutAction?
    @State private var failureMessage: String?

    var body: some View {
        let groups = ShortcutAction.groups
        let globalTitle = groups.last?.0

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(groups, id: \.0) { title, actions in
                    if title == globalTitle {
                        card {
                            LabeledContent("Restore app shortcuts") {
                                Button("Reset") { failureMessage = shortcuts.resetApp() }
                            }.padding(16)
                            if let failureMessage {
                                Text(failureMessage).foregroundStyle(.red).padding([.horizontal, .bottom], 16)
                            }
                        }
                    }
                    Text(title)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 16)
                        .accessibilityAddTraits(.isHeader)
                    card {
                        ForEach(actions) { action in
                            if action != actions.first { Divider() }
                            ShortcutRow(action: action, binding: shortcuts.binding(for: action),
                                        editingAction: $editingAction,
                                        onBeginRecording: { shortcuts.beginRecording() },
                                        onEndRecording: { shortcuts.endRecording() },
                                        onSave: { shortcuts.set($0, for: action) })
                            if let error = shortcuts.failures[action] {
                                Text(error).font(.caption).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding([.horizontal, .bottom], 16)
                            }
                        }
                    }
                }
            }.padding(16)
        }
        .font(.system(size: 13))
        .background(Color(white: colorScheme == .dark ? 0.13 : 0.94))
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        return VStack(spacing: 0, content: content)
            .background(Color(white: colorScheme == .dark ? 0.17 : 0.97), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.1)).allowsHitTesting(false) }
    }
}

private struct ShortcutRow: View {
    let action: ShortcutAction
    let binding: ShortcutBinding?
    @Binding var editingAction: ShortcutAction?
    let onBeginRecording: () -> Void
    let onEndRecording: () -> Void
    let onSave: (ShortcutBinding?) -> String?

    private var isEditing: Bool { editingAction == action }

    var body: some View {
        HStack {
            Text(action.title)
            Spacer()
            Button {
                editingAction = action
            } label: {
                Text(binding?.label ?? "Not set")
                    .fontWeight(.medium)
                    .foregroundStyle(binding == nil ? .secondary : .primary)
                    .frame(width: 150, height: 32)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        if isEditing {
                            RoundedRectangle(cornerRadius: 11)
                                .strokeBorder(Color.accentColor, lineWidth: 1.5)
                                .padding(-3)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(action.title) shortcut")
            .accessibilityValue(binding?.label ?? "Not set")
            .accessibilityHint("Press to record a new shortcut")
            .popover(
                isPresented: Binding(
                    get: { isEditing },
                    set: { presented in
                        if !presented, isEditing { editingAction = nil }
                    }
                ),
                arrowEdge: .bottom
            ) {
                ShortcutRecorderPopover(
                    currentBinding: binding,
                    onBeginRecording: onBeginRecording,
                    onEndRecording: onEndRecording,
                    onSave: onSave,
                    onDismiss: { editingAction = nil }
                )
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }
}

private struct ShortcutRecorderPopover: View {
    let currentBinding: ShortcutBinding?
    let onBeginRecording: () -> Void
    let onEndRecording: () -> Void
    let onSave: (ShortcutBinding?) -> String?
    let onDismiss: () -> Void

    @State private var candidate: ShortcutBinding?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 6) {
            Text("Press shortcut")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(candidate?.label ?? currentBinding?.label ?? "Not set")
                .font(.body.weight(.medium))
                .foregroundStyle(error != nil ? Color.red : currentBinding == nil ? Color.secondary : Color.green)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 8)
                .background((error != nil ? Color.red : currentBinding == nil ? .primary : .green).opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Recorded shortcut")
                .accessibilityValue(candidate?.label ?? currentBinding?.label ?? "Not set")
            if let error {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(currentBinding == nil ? "Add a letter, number, or key" : "Valid shortcut")
                    .font(.caption)
                    .foregroundStyle(currentBinding == nil ? Color.secondary : Color.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Clear") {
                if let failure = onSave(nil) {
                    error = failure
                } else {
                    onDismiss()
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(currentBinding == nil && candidate == nil)
            .padding(.top, 8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(width: 216)
        .background(ShortcutKeyMonitor(onEvent: handleKeyEvent))
        .onReceive(NotificationCenter.default.publisher(for: CaptureShortcuts.recorded)) { notification in
            if let binding = notification.object as? ShortcutBinding { save(binding) }
        }
        .onAppear { onBeginRecording() }
        .onDisappear { onEndRecording() }
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == UInt16(kVK_Escape), mods.isEmpty {
            onDismiss()
            return true
        }
        guard let parsed = ShortcutBinding(event: event) else {
            error = "Include at least one modifier key."
            return true
        }
        save(parsed)
        return true
    }

    private func save(_ binding: ShortcutBinding) {
        candidate = binding
        if let failure = onSave(binding) {
            error = failure
        } else {
            onDismiss()
        }
    }
}

private struct ShortcutKeyMonitor: NSViewRepresentable {
    let onEvent: (NSEvent) -> Bool

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.onEvent = onEvent
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.onEvent = onEvent
    }

    static func dismantleNSView(_ view: MonitorView, coordinator: ()) {
        view.stopMonitoring()
    }

    final class MonitorView: NSView {
        var onEvent: ((NSEvent) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, self.window?.isVisible == true, NSApp.isActive else { return event }
                if event.isARepeat { return nil }
                return onEvent?(event) == true ? nil : event
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
