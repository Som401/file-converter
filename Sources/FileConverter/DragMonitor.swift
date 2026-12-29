import AppKit
import ConverterCore

/// Notices when files are being dragged in another app while Shift is held.
///
/// It only watches mouse events and reads the current state of the Shift key,
/// neither of which needs the Accessibility permission. (Watching key events would.)
@MainActor
final class DragMonitor {
    /// Called once per drag, with the dragged files and the pointer position.
    var onShiftDrag: (([URL], NSPoint) -> Void)?
    /// Called shortly after the mouse button is released.
    var onDragEnd: (() -> Void)?

    private let pasteboard = NSPasteboard(name: .drag)
    private var monitors: [Any] = []
    private var timer: Timer?
    private var seenChange = 0
    private var files: [URL] = []
    private var hasFired = false

    func start() {
        guard monitors.isEmpty else { return }
        seenChange = pasteboard.changeCount
        let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseDown() }
        }
        let dragged = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseDragged() }
        }
        monitors = [down, dragged].compactMap { $0 }
    }

    private func mouseDown() {
        seenChange = pasteboard.changeCount
    }

    private func mouseDragged() {
        // A new change count means that this movement started a real drag.
        guard timer == nil, pasteboard.changeCount != seenChange else { return }
        seenChange = pasteboard.changeCount
        files = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !files.isEmpty else { return }
        hasFired = false

        // The release of another app's drag is not always reported, so the
        // button is checked directly until it comes up.
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard NSEvent.pressedMouseButtons & 1 == 1 else {
            timer?.invalidate()
            timer = nil
            files = []
            onDragEnd?()
            return
        }
        if !hasFired, NSEvent.modifierFlags.contains(.shift) {
            hasFired = true
            onShiftDrag?(files, NSEvent.mouseLocation)
        }
    }
}
