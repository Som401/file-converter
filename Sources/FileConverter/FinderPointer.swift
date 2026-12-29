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
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
            AXUIElementCreateSystemWide(), Float(mouse.x), Float(mainScreen.frame.maxY - mouse.y),
            &found) == .success, var element = found else { return nil }
        var owner: pid_t = 0
        guard AXUIElementGetPid(element, &owner) == .success, owner == finder.processIdentifier else { return nil }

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

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func fileURL(of element: AXUIElement) -> URL? {
        guard let url = attribute(kAXURLAttribute, of: element) as? URL, url.isFileURL else { return nil }
        return url
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        guard attribute(kAXRoleAttribute, of: element) as? String != kAXGroupRole else { return [] }
        return attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
    }
}
