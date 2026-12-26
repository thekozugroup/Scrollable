import SwiftUI

/// Sample the desktop behind the window rather than blurring captures inside the library.
struct SidebarSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if opaque || contrast == .increased {
                Color(nsColor: .windowBackgroundColor)
            } else {
                SidebarMaterial()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct SidebarMaterial: NSViewRepresentable {
        func makeNSView(context: Context) -> NSVisualEffectView {
            let view = NSVisualEffectView()
            view.material = .sidebar
            view.blendingMode = .behindWindow
            view.state = .followsWindowActiveState
            return view
        }

        func updateNSView(_ view: NSVisualEffectView, context: Context) {}
    }
}

/// Frost only the control. The gaps between controls stay transparent to scrolling and clicks.
struct FrostedSurface<Outline: InsettableShape>: View {
    let shape: Outline
    var highlighted = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque

    init(_ shape: Outline, highlighted: Bool = false) {
        self.shape = shape
        self.highlighted = highlighted
    }

    var body: some View {
        let dark = scheme == .dark
        let solid = opaque || contrast == .increased
        let tint = dark ? Color(white: 0.18) : .white
        ZStack {
            if !solid { shape.fill(.thinMaterial) }
            shape.fill(tint.opacity(solid ? 1 : (dark ? 0.63 : 0.68)))
            shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.46 : highlighted ? 0.22 : dark ? 0.16 : 0.1))
        }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.14 : highlighted ? 0.08 : 0.045), radius: 5, y: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ScrollEdgeFade: View {
    let color: Color
    let edge: VerticalEdge

    var body: some View {
        LinearGradient(colors: [color.opacity(0.82), color.opacity(0.46), .clear],
                       startPoint: edge == .top ? .top : .bottom,
                       endPoint: edge == .top ? .bottom : .top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct LibraryToolbarCapsule: ViewModifier {
    var height: CGFloat = 34
    var horizontalPadding: CGFloat = 0
    @State private var hovered = false

    func body(content: Content) -> some View {
        content.padding(.horizontal, horizontalPadding)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
            .background { FrostedSurface(Capsule(), highlighted: hovered) }
            .onHover { hovered = $0 }
    }
}

struct FrostedIconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .frame(width: 34, height: 34)
            .background { FrostedSurface(Circle(), highlighted: configuration.isPressed) }
            .contentShape(Circle())
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}
