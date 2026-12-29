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

    static func fileUnderPointer() -> URL? {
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
                return url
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
