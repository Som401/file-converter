import AppKit
import ConverterCore
import SwiftUI

let wheelGeometry = WheelGeometry(innerRadius: 44, outerRadius: 140)

@MainActor
final class WheelModel: ObservableObject {
    @Published var options: [OutputFormat] = []
    @Published var highlighted: Int?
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
    var onDrop: (([URL], OutputFormat) -> Void)?

    private let model = WheelModel()
    private let panel: WheelWindow
    private var files: [URL] = []
    private var previousApp: NSRunningApplication?
    private let side = wheelGeometry.outerRadius * 2 + 40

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
        model.title = files.count == 1 ? files[0].pathExtension.uppercased() : "\(files.count) files"
        model.options = options
        model.highlighted = nil

        var origin = NSPoint(x: point.x - side / 2, y: point.y - side / 2)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) })?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX), screen.maxX - side)
            origin.y = min(max(origin.y, screen.minY), screen.maxY - side)
        }
        panel.setFrameOrigin(origin)
        panel.takesKeyboard = forClicking
        panel.orderFrontRegardless()
        if forClicking {
            panel.makeKey()
            panel.makeFirstResponder(panel.contentView)
        }
        withAnimation(.spring(duration: 0.25)) { model.isShown = true }
        return true
    }

    func close() {
        model.isShown = false
        panel.orderOut(nil)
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

    var body: some View {
        ZStack {
            Circle()
                .fill(.regularMaterial)
                .frame(width: wheelGeometry.innerRadius * 2 - 8, height: wheelGeometry.innerRadius * 2 - 8)
            Text(model.title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: wheelGeometry.innerRadius * 2 - 20)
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
