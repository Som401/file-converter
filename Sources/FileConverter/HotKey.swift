import Carbon.HIToolbox

/// The system-wide shortcut ⌃⌥C. Registered shortcuts need no permission.
@MainActor
final class HotKey {
    static let label = "⌃⌥C"
    private static var action: (() -> Void)?
    private var reference: EventHotKeyRef?

    /// Returns false when another app already uses the shortcut.
    func register(_ action: @escaping () -> Void) -> Bool {
        Self.action = action
        var event = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { HotKey.action?() }
            return noErr
        }, 1, &event, nil, nil)
        return RegisterEventHotKey(
            UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey),
            EventHotKeyID(signature: OSType(0x46434E56), id: 1),
            GetApplicationEventTarget(), 0, &reference) == noErr
    }
}
