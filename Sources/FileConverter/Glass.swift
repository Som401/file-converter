import AppKit
import SwiftUI

extension View {
    /// A see-through surface: Liquid Glass on macOS 26 and later, a live blur before that.
    @ViewBuilder func glassSurface<S: Shape>(in shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background { BlurSurface(shape: shape) }
        }
        #else
        background { BlurSurface(shape: shape) }
        #endif
    }
}

struct BlurSurface<S: Shape>: View {
    let shape: S

    var body: some View {
        ZStack {
            shape.fill(.black.opacity(0.22)).blur(radius: 12).offset(y: 5)
            BlurView(material: .popover) { shape.path(in: $0).cgPath }
            shape.stroke(
                LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1)
        }
    }
}

/// Blurs what is behind the window. SwiftUI's own materials turn flat gray in a
/// window that is not active, which the wheel and results panel never are.
struct BlurView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    /// The visible area, in top-left coordinates; the whole view when nil.
    var path: ((CGRect) -> CGPath)?

    func makeNSView(context: Context) -> MaskedEffectView {
        let view = MaskedEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.path = path
        return view
    }

    func updateNSView(_ view: MaskedEffectView, context: Context) {
        view.path = path
        view.updateMask()
    }

    final class MaskedEffectView: NSVisualEffectView {
        var path: ((CGRect) -> CGPath)?

        override func layout() {
            super.layout()
            updateMask()
        }

        func updateMask() {
            guard let path, bounds.width > 0, bounds.height > 0 else { return }
            maskImage = NSImage(size: bounds.size, flipped: true) { rect in
                NSColor.black.setFill()
                NSBezierPath(cgPath: path(rect)).fill()
                return true
            }
        }
    }
}
