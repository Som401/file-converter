import AppKit
import ConverterCore
import SwiftUI

let wheelGeometry = WheelGeometry(innerRadius: 56, outerRadius: 158)

@MainActor
final class WheelModel: ObservableObject {
    @Published var options: [OutputFormat] = []
    @Published var highlighted: Int? {
        didSet {
            // A light tap on the trackpad as the pointer moves onto a slice.
            if let highlighted, highlighted != oldValue {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        }
    }
    /// Where the pointer is inside the wheel's window, so that the wheel grows from it.
    @Published var origin = UnitPoint.center
    @Published var isShown = false
    @Published var title = ""
    @Published var file: URL?
}

private final class WheelWindow: NSPanel {
    // Only takes the keyboard when opened by the shortcut, never during a drag.
    var takesKeyboard = false
    override var canBecomeKey: Bool { takesKeyboard }
}

/// The wheel that appears at the pointer during a drag. It must never become the
/// active window, or Finder would lose focus and end the drag.
@MainActor
final class WheelController {
    var onDrop: (([URL], OutputFormat) -> Void)?

    private let model = WheelModel()
    private let panel: WheelWindow
    private var files: [URL] = []
    private var previousApp: NSRunningApplication?
    private let side = wheelGeometry.outerRadius * 2 + 60

    init() {
        panel = WheelWindow(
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
            self?.returnToPreviousApp()
            self?.onDrop?(files, format)
        }
        view.onPick = { [weak self] format in
            guard let self else { return }
            let files = self.files
            self.close()
            self.returnToPreviousApp()
            if let format { self.onDrop?(files, format) }
        }
        panel.contentView = view
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// Opens the wheel for a drag, or for clicking when `forClicking` is true.
    /// Returns false when the files cannot be converted.
    @discardableResult
    func show(for files: [URL], at point: NSPoint, forClicking: Bool = false) -> Bool {
        let options = OutputFormat.options(for: files).filter(\.isAvailable)
        guard !options.isEmpty else { return false }
        self.files = files
        previousApp = NSApp.isActive ? nil : NSWorkspace.shared.frontmostApplication
        model.file = files.first
        model.title = files.count == 1 ? files[0].pathExtension.uppercased() : "\(files.count) files"
        model.options = options
        model.highlighted = nil

        var origin = NSPoint(x: point.x - side / 2, y: point.y - side / 2)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) })?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX), screen.maxX - side)
            origin.y = min(max(origin.y, screen.minY), screen.maxY - side)
        }
        panel.setFrameOrigin(origin)
        model.origin = UnitPoint(x: (point.x - origin.x) / side, y: 1 - (point.y - origin.y) / side)
        panel.ignoresMouseEvents = false
        panel.takesKeyboard = forClicking
        panel.orderFrontRegardless()
        if forClicking {
            panel.makeKey()
            panel.makeFirstResponder(panel.contentView)
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { model.isShown = true }
        return true
    }

    func close() {
        guard model.isShown else { return }
        // Leave the way it came: back into the pointer.
        panel.ignoresMouseEvents = true
        withAnimation(.spring(response: 0.2, dampingFraction: 1)) { model.isShown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, !self.model.isShown else { return }
            self.panel.orderOut(nil)
        }
    }

    /// Accepting a drop can bring this app forward. Checks for a moment and hands
    /// control back, so that Finder stays in front.
    private func returnToPreviousApp() {
        guard let previousApp else { return }
        self.previousApp = nil
        Task {
            for _ in 0..<10 {
                if NSApp.isActive {
                    NSApp.yieldActivation(to: previousApp)
                    previousApp.activate()
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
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
    /// A format chosen by click or keyboard, or nil when cancelled.
    var onPick: ((OutputFormat?) -> Void)?
    private let model: WheelModel

    init(model: WheelModel) {
        self.model = model
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        let hosting = NSHostingView(rootView: WheelView(model: model))
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Clicking and keyboard

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { self }

    override func mouseMoved(with event: NSEvent) {
        let slice = slice(at: event.locationInWindow)
        if model.highlighted != slice { model.highlighted = slice }
    }

    override func mouseDown(with event: NSEvent) {
        onPick?(slice(at: event.locationInWindow).map { model.options[$0] })
    }

    override func keyDown(with event: NSEvent) {
        let count = model.options.count
        switch event.keyCode {
        case 53: onPick?(nil) // Escape
        case 36, 76: if let slice = model.highlighted { onPick?(model.options[slice]) } // Return
        case 124, 125: model.highlighted = model.highlighted.map { ($0 + 1) % count } ?? 0 // Right, down
        case 123, 126: model.highlighted = model.highlighted.map { ($0 + count - 1) % count } ?? 0 // Left, up
        default: super.keyDown(with: event)
        }
    }

    // MARK: Dropping

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { update(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { update(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { model.highlighted = nil }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let slice = slice(at: sender.draggingLocation),
              let files = sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !files.isEmpty else { return false }
        let format = model.options[slice]
        // Let Finder finish its side of the drag before the work starts.
        DispatchQueue.main.async { [weak self] in self?.onDrop?(files, format) }
        return true
    }

    private func update(_ sender: NSDraggingInfo) -> NSDragOperation {
        let slice = slice(at: sender.draggingLocation)
        if model.highlighted != slice { model.highlighted = slice }
        guard slice != nil else { return [] }
        return sender.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }

    private func slice(at windowPoint: NSPoint) -> Int? {
        let point = convert(windowPoint, from: nil)
        return wheelGeometry.slice(
            at: CGPoint(x: point.x - bounds.midX, y: point.y - bounds.midY), count: model.options.count)
    }
}

private struct WheelView: View {
    @ObservedObject var model: WheelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            surface
            ForEach(Array(model.options.enumerated()), id: \.element) { index, format in
                slice(index, format)
            }
            center
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(model.isShown || reduceMotion ? 1 : 0.4, anchor: model.origin)
        .opacity(model.isShown ? 1 : 0)
        .animation(.spring(response: 0.25, dampingFraction: 1), value: model.highlighted)
    }

    private var surface: some View {
        let radius = wheelGeometry.outerRadius + 7
        return Color.clear
            .frame(width: radius * 2, height: radius * 2)
            .glassSurface(in: Circle())
    }

    private func slice(_ index: Int, _ format: OutputFormat) -> some View {
        let isHighlighted = model.highlighted == index
        let shape = SliceShape(index: index, count: model.options.count)
        let middle = wheelGeometry.center(of: index, count: model.options.count)
        return ZStack {
            shape.fill(.primary.opacity(0.055))
            shape
                .fill(LinearGradient(
                    colors: [format.tint.opacity(0.95), format.tint.opacity(0.75)],
                    startPoint: .top, endPoint: .bottom))
                .shadow(color: format.tint.opacity(0.5), radius: 10)
                .opacity(isHighlighted ? 1 : 0)
            VStack(spacing: 5) {
                Image(systemName: format.symbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(isHighlighted ? Color.white : format.tint)
                Text(format.displayName)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(isHighlighted ? Color.white : Color.primary)
            }
            .scaleEffect(isHighlighted ? 1.12 : 1)
            .offset(x: middle.x, y: -middle.y)
        }
        // The slice under the pointer grows out of the ring.
        .scaleEffect(isHighlighted && !reduceMotion ? 1.05 : 1)
        .zIndex(isHighlighted ? 1 : 0)
    }

    private var center: some View {
        VStack(spacing: 4) {
            if let file = model.file {
                Thumbnail(url: file, size: 44)
            }
            Text(model.highlighted.map { "to \(model.options[$0].displayName)" } ?? model.title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .frame(width: wheelGeometry.innerRadius * 2 - 24)
    }
}

/// One slice with rounded corners and an even gap to its neighbors.
private struct SliceShape: Shape {
    let index: Int
    let count: Int

    func path(in rect: CGRect) -> Path {
        let corner: CGFloat = 9
        let gap: CGFloat = 5
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = wheelGeometry.outerRadius - corner
        let inner = wheelGeometry.innerRadius + corner
        let size = 2 * CGFloat.pi / CGFloat(count)
        let start = CGFloat(index) * size - size / 2 - .pi / 2
        // Draw a smaller slice, then thicken its outline to round the corners.
        let outerInset = count > 1 ? asin((gap / 2 + corner) / outer) : 0
        let innerInset = count > 1 ? asin((gap / 2 + corner) / inner) : 0
        var path = Path()
        path.addArc(center: center, radius: outer, startAngle: .radians(start + outerInset),
                    endAngle: .radians(start + size - outerInset), clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: .radians(start + size - innerInset),
                    endAngle: .radians(start + innerInset), clockwise: true)
        path.closeSubpath()
        return path.union(path.strokedPath(StrokeStyle(lineWidth: corner * 2, lineJoin: .round)))
    }
}
