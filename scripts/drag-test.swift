// Uses the wheel with real mouse and keyboard events, for the automatic build.
// Usage: drag-test <x> <y> <screenshot folder> drag|shortcut|click [screenshot prefix]
import CoreGraphics
import Foundation

let args = CommandLine.arguments
let start = CGPoint(x: Double(args[1])!, y: Double(args[2])!)
let shots = args[3]
let prefix = args.count > 5 ? args[5] : ""
let source = CGEventSource(stateID: .hidSystemState)

func mouse(_ type: CGEventType, _ point: CGPoint) {
    CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
        .post(tap: .cghidEventTap)
    usleep(20_000)
}
func shift(_ down: Bool) {
    let event = CGEvent(keyboardEventSource: source, virtualKey: 56, keyDown: down)
    event?.flags = down ? .maskShift : []
    event?.post(tap: .cghidEventTap)
}
func capture(_ name: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    process.arguments = ["-x", "\(shots)/\(name).png"]
    try? process.run()
    process.waitUntilExit()
}

if args[4] == "click" {
    mouse(.mouseMoved, start)
    mouse(.leftMouseDown, start)
    mouse(.leftMouseUp, start)
    exit(0)
}

if args[4] == "shortcut" {
    mouse(.mouseMoved, start)
    usleep(300_000)
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: 8, keyDown: down)
        event?.flags = [.maskControl, .maskAlternate]
        event?.post(tap: .cghidEventTap)
        usleep(50_000)
    }
    usleep(900_000)
    let slice = CGPoint(x: start.x, y: start.y - 90)
    mouse(.mouseMoved, slice)
    usleep(400_000)
    capture(prefix + "shortcut-wheel")
    mouse(.leftMouseDown, slice)
    mouse(.leftMouseUp, slice)
    usleep(1_500_000)
    exit(0)
}

mouse(.mouseMoved, start)
usleep(300_000)
mouse(.leftMouseDown, start)
usleep(400_000)
for step in 1...40 { mouse(.leftMouseDragged, CGPoint(x: start.x + Double(step) * 5, y: start.y + Double(step))) }
let center = CGPoint(x: start.x + 200, y: start.y + 40)
shift(true)
usleep(700_000)
for step in 1...18 { mouse(.leftMouseDragged, CGPoint(x: center.x, y: center.y - Double(step) * 5)) }
usleep(500_000)
capture(prefix + "wheel")
mouse(.leftMouseUp, CGPoint(x: center.x, y: center.y - 90))
shift(false)
usleep(1_500_000)
capture(prefix + "result")
