import AppKit
import ConverterCore
import SwiftUI

let wheelGeometry = WheelGeometry(innerRadius: 61, outerRadius: 153)

@MainActor
final class WheelModel: ObservableObject {
    @Published var options: [FileAction] = []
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
    var onDrop: (([URL], FileAction) -> Void)?

    private let model = WheelModel()
    private let panel: WheelWindow
    private var files: [URL] = []
    private var previousApp: NSRunningApplication?
    private let side = wheelGeometry.outerRadius * 2 + 110

    init() {
        panel = WheelWindow(
            contentRect: NSRect(x: 0, y: 0, width: side, height: side),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        // Otherwise showing this while the app is hidden brings back the main window too.
        panel.canHide = false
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
        let options = FileAction.options(for: files).filter { $0.missingTool(for: files) == nil }
        guard !options.isEmpty else { return false }
        self.files = files
        previousApp = NSApp.isActive ? nil : NSWorkspace.shared.frontmostApplication
        model.title = files.count == 1 ? files[0].pathExtension.uppercased() : "\(files.count) files"
        model.options = options
        model.highlighted = nil

        var origin = NSPoint(x: point.x - side / 2, y: point.y - side / 2)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) })?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX), screen.maxX - side)
            origin.y = min(max(origin.y, screen.minY), screen.maxY - side)
        }
        AppDelegate.putAwayWindows()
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
    var onDrop: (([URL], FileAction) -> Void)?
    /// A format chosen by click or keyboard, or nil when cancelled.
    var onPick: ((FileAction?) -> Void)?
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

    private let ringRadius = wheelGeometry.outerRadius + 7
    private var chosen: FileAction? { model.highlighted.map { model.options[$0] } }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.wheelRing)
                .frame(width: ringRadius * 2, height: ringRadius * 2)
                .shadow(color: .black.opacity(0.22), radius: 18, y: 6)
            ForEach(Array(model.options.enumerated()), id: \.element) { index, format in
                slice(index, format)
            }
            center
            caption.offset(y: ringRadius + 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(model.isShown || reduceMotion ? 1 : 0.4, anchor: model.origin)
        .opacity(model.isShown ? 1 : 0)
        .animation(.spring(response: 0.25, dampingFraction: 1), value: model.highlighted)
    }

    private func slice(_ index: Int, _ format: FileAction) -> some View {
        let isHighlighted = model.highlighted == index
        let shape = SliceShape(index: index, count: model.options.count)
        let middle = wheelGeometry.center(of: index, count: model.options.count)
        let side = (wheelGeometry.outerRadius + 40) * 2
        return ZStack {
            shape.fill(Color.wheelSlice)
            shape.fill(RadialGradient(
                colors: [.wheelGlow, .wheelGlow.opacity(0)],
                center: UnitPoint(x: 0.5 + middle.x / side, y: 0.5 - middle.y / side),
                startRadius: 0, endRadius: 52))
            shape.stroke(Color.wheelOutline, lineWidth: 1)
            shape.fill(Color.brand).opacity(isHighlighted ? 1 : 0)
            Text(format.displayName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isHighlighted ? Color.white : Color.primary)
                .offset(x: middle.x, y: -middle.y)
        }
        .frame(width: side, height: side)
    }

    private var center: some View {
        ZStack {
            Circle()
                .fill(Color.wheelCenter)
                .frame(width: wheelGeometry.innerRadius * 2 - 14, height: wheelGeometry.innerRadius * 2 - 14)
            Text(chosen?.displayName ?? model.title)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
                .padding(.horizontal, 8)
                .frame(width: 88, height: 40)
                .background {
                    Capsule().fill(Color.wheelPill).shadow(color: .black.opacity(0.1), radius: 5, y: 2)
                }
        }
    }

    /// Readable on any desktop, so it sits on its own small surface.
    private var caption: some View {
        Text(chosen?.caption ?? "Choose a format")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .contentTransition(.opacity)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background { Capsule().fill(Color.wheelCenter).shadow(color: .black.opacity(0.15), radius: 5, y: 2) }
    }
}

/// One slice with straight sides, an even gap to its neighbors, and corners that
/// are rounder on the outside than on the inside.
private struct SliceShape: Shape {
    let index: Int
    let count: Int

    func path(in rect: CGRect) -> Path {
        let outer = wheelGeometry.outerRadius
        let inner = wheelGeometry.innerRadius
        let outerCorner: CGFloat = count > 6 ? 22 : 26
        let innerCorner: CGFloat = 10
        let gap: CGFloat = count > 1 ? 6 : 0
        let size = 2 * CGFloat.pi / CGFloat(count)
        let start = CGFloat(index) * size - size / 2 - .pi / 2
        let end = start + size
        let center = CGPoint(x: rect.midX, y: rect.midY)

        func point(_ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
            CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        /// The angle that keeps half the gap clear at this distance.
        func inset(_ radius: CGFloat) -> CGFloat { asin(gap / 2 / radius) }

        var path = Path()
        path.move(to: point(outer - outerCorner, start + inset(outer - outerCorner)))
        path.addQuadCurve(to: point(outer, start + inset(outer) + outerCorner / outer),
                          control: point(outer, start + inset(outer)))
        path.addArc(center: center, radius: outer,
                    startAngle: .radians(start + inset(outer) + outerCorner / outer),
                    endAngle: .radians(end - inset(outer) - outerCorner / outer), clockwise: false)
        path.addQuadCurve(to: point(outer - outerCorner, end - inset(outer - outerCorner)),
                          control: point(outer, end - inset(outer)))
        path.addLine(to: point(inner + innerCorner, end - inset(inner + innerCorner)))
        path.addQuadCurve(to: point(inner, end - inset(inner) - innerCorner / inner),
                          control: point(inner, end - inset(inner)))
        path.addArc(center: center, radius: inner,
                    startAngle: .radians(end - inset(inner) - innerCorner / inner),
                    endAngle: .radians(start + inset(inner) + innerCorner / inner), clockwise: true)
        path.addQuadCurve(to: point(inner + innerCorner, start + inset(inner + innerCorner)),
                          control: point(inner, start + inset(inner)))
        path.closeSubpath()
        return path
    }
}
