import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = DragMonitor()
    private let wheel = WheelController()
    private let results = ResultsController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["wheelEnabled": true])
        monitor.onShiftDrag = { [wheel] files, point in
            if UserDefaults.standard.bool(forKey: "wheelEnabled") { wheel.show(for: files, at: point) }
        }
        monitor.onDragEnd = { [wheel] in wheel.closeSoon() }
        wheel.onDrop = { [results] files, format in results.convert(files, to: format) }
        monitor.start()
    }

    /// The app keeps running in the menu bar so that the wheel stays available.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
