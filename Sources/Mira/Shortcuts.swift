import Carbon.HIToolbox
import Foundation
import LayoutCore

struct Shortcut: Identifiable {
    let move: WindowMove
    let code: Int
    let label: String
    let title: String
    let again: String
    var id: String { move.rawValue }

    static let all = [
        Shortcut(move: .left, code: kVK_LeftArrow, label: "←", title: "Left half", again: "Moves to the display on the left"),
        Shortcut(move: .right, code: kVK_RightArrow, label: "→", title: "Right half", again: "Moves to the display on the right"),
        Shortcut(move: .up, code: kVK_UpArrow, label: "↑", title: "Top half", again: "Moves to the display above"),
        Shortcut(move: .down, code: kVK_DownArrow, label: "↓", title: "Bottom half", again: "Moves to the display below"),
        Shortcut(move: .fill, code: kVK_Return, label: "↩", title: "Fill the screen", again: "Restores the window"),
        Shortcut(move: .leftSide, code: kVK_ANSI_L, label: "L", title: "Left side", again: "Stays on this display"),
    ]
}

/// Registers system-wide shortcuts. This needs no permission; only moving the windows does.
final class ShortcutCenter {
    private var registered: [EventHotKeyRef] = []
    private let pressed: (Shortcut) -> Void

    init(pressed: @escaping (Shortcut) -> Void) {
        self.pressed = pressed
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let center = Unmanaged<ShortcutCenter>.fromOpaque(context!).takeUnretainedValue()
            if Shortcut.all.indices.contains(Int(id.id)) { center.pressed(Shortcut.all[Int(id.id)]) }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Returns the shortcuts that couldn't be registered.
    func register(commandShift: Bool) -> [Shortcut] {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        let modifiers = commandShift ? cmdKey | shiftKey : controlKey | optionKey
        return Shortcut.all.enumerated().compactMap { index, shortcut in
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x4D49_5241, id: UInt32(index)) // "MIRA"
            let status = RegisterEventHotKey(UInt32(shortcut.code), UInt32(modifiers), id,
                                             GetApplicationEventTarget(), 0, &ref)
            guard status == noErr, let ref else { return shortcut }
            registered.append(ref)
            return nil
        }
    }
}
