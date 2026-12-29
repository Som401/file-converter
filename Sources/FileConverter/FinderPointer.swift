import AppKit
import ApplicationServices

/// Finds the file under the mouse pointer in Finder. This reads Finder's window
/// through the Accessibility interface, so it needs that permission.
@MainActor
enum FinderPointer {
    /// Whether the permission is granted. Asks the user for it when it is not.
    static func isAllowed() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// The file under the pointer, or every selected file when it is one of them.
    static func filesUnderPointer() -> [URL] {
        guard let (url, element) = fileUnderPointer() else { return [] }
        var current = element
        for _ in 0..<6 {
            for name in [kAXSelectedChildrenAttribute, kAXSelectedRowsAttribute] {
                let selected = (attribute(name, of: current) as? [AXUIElement] ?? []).compactMap(firstURL)
                if selected.contains(url) { return selected }
            }
            guard let parent = attribute(kAXParentAttribute, of: current),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            current = parent as! AXUIElement
        }
        return [url]
    }

    /// The file of an icon or a list row, whose name sits a few levels down.
    private static func firstURL(in element: AXUIElement) -> URL? {
        if let url = fileURL(of: element) { return url }
        let inside = attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
        return inside.lazy.compactMap { child in
            fileURL(of: child) ?? (attribute(kAXChildrenAttribute, of: child) as? [AXUIElement] ?? [])
                .lazy.compactMap(fileURL).first
        }.first
    }

    private static func fileUnderPointer() -> (URL, AXUIElement)? {
        guard let finder = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.finder").first,
              let mainScreen = NSScreen.screens.first else { return nil }
        // Accessibility measures from the top of the main screen, AppKit from the bottom.
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x, y: mainScreen.frame.maxY - mouse.y)
        guard var element = element(at: point, in: AXUIElementCreateSystemWide(), ownedBy: finder)
            // Some apps lay an invisible window over the whole desktop. Look through it.
            ?? (isCovered(point, finder: finder) ? nil : self.element(
                at: point, in: AXUIElementCreateApplication(finder.processIdentifier), ownedBy: finder))
        else { return nil }

        // The pointer may be on an icon, its name or a cell in its row.
        for _ in 0..<5 {
            if let url = fileURL(of: element) ?? children(of: element).lazy.compactMap(fileURL).first {
                return (url, element)
            }
            let role = attribute(kAXRoleAttribute, of: element) as? String
            guard role != kAXRowRole, let parent = attribute(kAXParentAttribute, of: element),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            let next = parent as! AXUIElement
            // Containers hold every file in the window, so stop before them.
            let nextRole = attribute(kAXRoleAttribute, of: next) as? String
            guard [kAXRowRole, kAXCellRole, kAXGroupRole, kAXImageRole].contains(nextRole ?? "") else { return nil }
            element = next
        }
        return nil
    }

    private static func element(
        at point: CGPoint, in root: AXUIElement, ownedBy app: NSRunningApplication
    ) -> AXUIElement? {
        var found: AXUIElement?
        var owner: pid_t = 0
        guard AXUIElementCopyElementAtPosition(root, Float(point.x), Float(point.y), &found) == .success,
              let found, AXUIElementGetPid(found, &owner) == .success, owner == app.processIdentifier else { return nil }
        return found
    }

    /// Whether an ordinary window of another app is in front of Finder at this point.
    private static func isCovered(_ point: CGPoint, finder: NSRunningApplication) -> Bool {
        let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let front = windows.first { window in
            guard window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
            return frame.contains(point)
        }
        guard let front else { return false }
        return front[kCGWindowOwnerPID as String] as? pid_t != finder.processIdentifier
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func fileURL(of element: AXUIElement) -> URL? {
        guard let url = attribute(kAXURLAttribute, of: element) as? URL, url.isFileURL else { return nil }
        // Finder names files by number, and looking that up needs access to the folder.
        // Listing the desktop makes macOS ask for it.
        guard url.path.hasPrefix("/.file/") else { return url }
        if let path = (url as NSURL).filePathURL, !path.path.hasPrefix("/.file/") { return path }
        guard let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else { return nil }
        _ = try? FileManager.default.contentsOfDirectory(atPath: desktop.path)
        if let path = (url as NSURL).filePathURL, !path.path.hasPrefix("/.file/") { return path }
        guard let name = attribute("AXFilename", of: element) as? String else { return nil }
        let file = desktop.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        guard attribute(kAXRoleAttribute, of: element) as? String != kAXGroupRole else { return [] }
        return attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
    }
}
