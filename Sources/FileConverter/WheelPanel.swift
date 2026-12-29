import AppKit
import ConverterCore
import SwiftUI

let wheelGeometry = WheelGeometry(innerRadius: 44, outerRadius: 140)

@MainActor
final class WheelModel: ObservableObject {
    @Published var options: [OutputFormat] = []
    @Published var highlighted: Int?
    @Published var isShown = false
}

/// The wheel that appears at the pointer during a drag. It must never become the
/// active window, or Finder would lose focus and end the drag.
@MainActor
final class WheelController {
    var onDrop: (([URL], OutputFormat) -> Void)?

    private let model = WheelModel()
    private let panel: NSPanel
    private let side = wheelGeometry.outerRadius * 2 + 40

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: side, height: side),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let view = WheelDropView(model: model)
        view.onDrop = { [weak self] files, format in
            self?.close()
            self?.onDrop?(files, format)
        }
        panel.contentView = view
    }

    func show(for files: [URL], at point: NSPoint) {
        let options = OutputFormat.options(for: files).filter(\.isAvailable)
        guard !options.isEmpty else { return }
        model.options = options
        model.highlighted = nil

        var origin = NSPoint(x: point.x - side / 2, y: point.y - side / 2)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) })?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX), screen.maxX - side)
            origin.y = min(max(origin.y, screen.minY), screen.maxY - side)
        }
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        withAnimation(.spring(duration: 0.25)) { model.isShown = true }
    }

    func close() {
        model.isShown = false
        panel.orderOut(nil)
    }

    /// Closes after a short wait, so that a drop on the wheel is delivered first.
    func closeSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            if NSEvent.pressedMouseButtons & 1 == 0 { self?.close() }
        }
    }
}

private final class WheelDropView: NSView {
    var onDrop: (([URL], OutputFormat) -> Void)?
    private let model: WheelModel

    init(model: WheelModel) {
        self.model = model
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        let hosting = NSHostingView(rootView: WheelView(model: model))
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { update(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { update(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { model.highlighted = nil }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let slice = slice(under: sender),
              let files = sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !files.isEmpty else { return false }
        let format = model.options[slice]
        // Let Finder finish its side of the drag before the work starts.
        DispatchQueue.main.async { [weak self] in self?.onDrop?(files, format) }
        return true
    }

    private func update(_ sender: NSDraggingInfo) -> NSDragOperation {
        let slice = slice(under: sender)
        if model.highlighted != slice { model.highlighted = slice }
        guard slice != nil else { return [] }
        return sender.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }

    private func slice(under sender: NSDraggingInfo) -> Int? {
        let point = convert(sender.draggingLocation, from: nil)
        return wheelGeometry.slice(
            at: CGPoint(x: point.x - bounds.midX, y: point.y - bounds.midY), count: model.options.count)
    }
}

private struct WheelView: View {
    @ObservedObject var model: WheelModel

    var body: some View {
        ZStack {
            ForEach(Array(model.options.enumerated()), id: \.element) { index, format in
                let isHighlighted = model.highlighted == index
                let slice = SliceShape(index: index, count: model.options.count)
                let center = wheelGeometry.center(of: index, count: model.options.count)
                slice
                    .fill(.regularMaterial)
                    .overlay { slice.fill(Color.accentColor.opacity(isHighlighted ? 1 : 0)) }
                    .overlay { slice.stroke(.primary.opacity(0.12), lineWidth: 0.5) }
                Text(format.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isHighlighted ? Color.white : Color.primary)
                    .offset(x: center.x, y: -center.y)
            }
        }
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .scaleEffect(model.isShown ? 1 : 0.85)
        .opacity(model.isShown ? 1 : 0)
        .animation(.easeOut(duration: 0.12), value: model.highlighted)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SliceShape: Shape {
    let index: Int
    let count: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let size = 360 / Double(count)
        let gap = count > 1 ? 1.0 : 0
        let start = Angle.degrees(Double(index) * size - size / 2 - 90 + gap)
        let end = Angle.degrees(Double(index) * size + size / 2 - 90 - gap)
        var path = Path()
        path.addArc(center: center, radius: wheelGeometry.outerRadius, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: center, radius: wheelGeometry.innerRadius, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}
