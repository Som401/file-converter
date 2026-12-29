import AppKit
import ConverterCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The files in the main window.
    let store = ConversionStore()
    /// Set by the window, which SwiftUI alone can open again once closed.
    var showMainWindow: (() -> Void)?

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

    /// Files opened with the app or dropped on its Dock icon. SwiftUI's onOpenURL
    /// passes on only the first of several.
    func application(_ application: NSApplication, open urls: [URL]) {
        store.add(urls)
        showMainWindow?()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func openWheelAtPointer() {
        guard FinderPointer.isAllowed() else { return }
        let files = FinderPointer.filesUnderPointer()
        guard !files.isEmpty else {
            results.show(message: "No file found under the pointer. Point at a file in Finder or on the desktop.")
            return
        }
        if !openWheel(for: files, at: NSEvent.mouseLocation, forClicking: true) {
            results.show(message: files.count == 1
                ? "\(files[0].lastPathComponent) cannot be converted yet."
                : "These files have no format in common to convert to.")
        }
    }

    private func openWheel(for files: [URL], at point: NSPoint, forClicking: Bool) -> Bool {
        if wheel.show(for: files, at: point, forClicking: forClicking) { return true }
        // Convertible, but the tool is missing: the attempt shows how to install it.
        guard let action = FileAction.options(for: files).first else { return false }
        results.perform(action, on: files)
        return true
    }

    /// Clicking the Dock icon brings the window back, also after `putAwayWindows`.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showMainWindow?()
        return true
    }

    /// While the app is hidden, using the wheel would make macOS show the main window
    /// again, on top of the files. Closing it first keeps it away.
    static func putAwayWindows() {
        guard NSApp.isHidden else { return }
        for window in NSApp.windows where window.styleMask.contains(.titled) { window.orderOut(nil) }
    }

    /// The app keeps running in the menu bar so that the wheel stays available.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
