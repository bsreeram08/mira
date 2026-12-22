import Carbon.HIToolbox

/// A group of system-wide shortcuts. macOS tells us only when one of these is pressed, never what else is typed,
/// and it needs no permission.
final class HotKeys {
    private let signature: OSType
    private let pressed: (Int) -> Void
    private var registered: [EventHotKeyRef] = []

    /// `signature` must differ between groups.
    init(signature: OSType, pressed: @escaping (Int) -> Void) {
        self.signature = signature
        self.pressed = pressed
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let me = Unmanaged<HotKeys>.fromOpaque(context!).takeUnretainedValue()
            guard id.signature == me.signature else { return OSStatus(eventNotHandledErr) }
            me.pressed(Int(id.id))
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Replaces the group's shortcuts. Returns the positions of any that another app already has.
    @discardableResult
    func register(_ codes: [Int], modifiers: Int) -> [Int] {
        clear()
        return codes.enumerated().compactMap { index, code in
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(code), UInt32(modifiers),
                                             EventHotKeyID(signature: signature, id: UInt32(index)),
                                             GetApplicationEventTarget(), 0, &ref)
            guard status == noErr, let ref else { return index }
            registered.append(ref)
            return nil
        }
    }

    func clear() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
    }
}
