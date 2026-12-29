import AppKit
import ConverterCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = DragMonitor()
    private let wheel = WheelController()
    private let hotKey = HotKey()
    private let results = ResultsController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["wheelEnabled": true])
        monitor.onShiftDrag = { [weak self] files, point in
            guard UserDefaults.standard.bool(forKey: "wheelEnabled") else { return }
            _ = self?.openWheel(for: files, at: point, forClicking: false)
        }
        monitor.onDragEnd = { [wheel] in wheel.closeSoon() }
        wheel.onDrop = { [results] files, action in results.perform(action, on: files) }
        monitor.start()
        if !hotKey.register({ [weak self] in self?.openWheelAtPointer() }) {
            NSLog("The shortcut \(HotKey.label) is already used by another app.")
        }
    }

    private func openWheelAtPointer() {
        guard FinderPointer.isAllowed() else { return }
        let files = FinderPointer.filesUnderPointer()
        guard !files.isEmpty, openWheel(for: files, at: NSEvent.mouseLocation, forClicking: true) else {
            NSSound.beep()
            return
        }
    }

    private func openWheel(for files: [URL], at point: NSPoint, forClicking: Bool) -> Bool {
        if wheel.show(for: files, at: point, forClicking: forClicking) { return true }
        // Convertible, but the tool is missing: the attempt shows how to install it.
        guard let action = FileAction.options(for: files).first else { return false }
        results.perform(action, on: files)
        return true
    }

    /// The app keeps running in the menu bar so that the wheel stays available.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
