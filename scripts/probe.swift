import AppKit
import ApplicationServices
let p = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")[0]
func attr(_ n: String, _ e: AXUIElement) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func line(_ e: AXUIElement) -> String {
    var pid: pid_t = 0; AXUIElementGetPid(e, &pid)
    var names: CFArray?; AXUIElementCopyAttributeNames(e, &names)
    return "\(NSRunningApplication(processIdentifier: pid)?.localizedName ?? "pid \(pid)") role=\(attr("AXRole", e) ?? "-" as CFString) sub=\(attr("AXSubrole", e) ?? "-" as CFString) title=\(attr("AXTitle", e) ?? "-" as CFString) url=\(attr("AXURL", e).map { "\($0)" } ?? "-") file=\(attr("AXFilename", e) ?? "-" as CFString) kids=\((attr("AXChildren", e) as? [AXUIElement])?.count ?? -1) sel=\((attr("AXSelectedChildren", e) as? [AXUIElement])?.count ?? -1) names=\((names as? [String] ?? []).joined(separator: ","))"
}
print("PROBE trusted", AXIsProcessTrusted())
for (label, root) in [("system", AXUIElementCreateSystemWide()), ("finder", AXUIElementCreateApplication(finder.processIdentifier))] {
    var hit: AXUIElement?
    let r = AXUIElementCopyElementAtPosition(root, Float(p.x), Float(p.y), &hit)
    print("PROBE \(label) result \(r.rawValue)")
    var e = hit
    for i in 0..<7 { guard let x = e else { break }; print("PROBE \(label) \(i) \(line(x))"); e = attr("AXParent", x).map { $0 as! AXUIElement } }
    if let hit { for c in (attr("AXChildren", hit) as? [AXUIElement] ?? []).prefix(4) { print("PROBE \(label) child \(line(c))") } }
}
for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]] {
    let b = CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! CFDictionary)!
    if b.contains(p) { print("PROBE window layer=\(w["kCGWindowLayer"]!) \(w["kCGWindowOwnerName"] ?? "") \(b)") }
}
