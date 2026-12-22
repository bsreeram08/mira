import AppKit
import Carbon.HIToolbox
import LayoutCore

/// Carries out every action except window moves, which the model handles.
func carryOut(_ action: MouseAction) {
    switch action {
    case .none, .windowLeft, .windowRight, .windowFill: break
    case .back: press(kVK_ANSI_LeftBracket, .maskCommand)
    case .forward: press(kVK_ANSI_RightBracket, .maskCommand)
    case .missionControl: missionControl([])
    case .showDesktop: missionControl(["1"])
    case .appWindows: missionControl(["2"])
    case .spaceLeft: press(kVK_LeftArrow, [.maskControl, .maskSecondaryFn, .maskNumericPad])
    case .spaceRight: press(kVK_RightArrow, [.maskControl, .maskSecondaryFn, .maskNumericPad])
    case .playPause: media(NX_KEYTYPE_PLAY)
    case .volumeUp: media(NX_KEYTYPE_SOUND_UP)
    case .volumeDown: media(NX_KEYTYPE_SOUND_DOWN)
    case .mute: media(NX_KEYTYPE_MUTE)
    case .copy: press(kVK_ANSI_C, .maskCommand)
    case .paste: press(kVK_ANSI_V, .maskCommand)
    case .undo: press(kVK_ANSI_Z, .maskCommand)
    case .screenshot: press(kVK_ANSI_4, [.maskCommand, .maskShift])
    }
}

func turnThumbWheel(_ use: ThumbWheelUse, forward: Bool) {
    switch use {
    case .scroll: break
    case .volume: media(forward ? NX_KEYTYPE_SOUND_UP : NX_KEYTYPE_SOUND_DOWN)
    case .tabs: press(kVK_Tab, forward ? .maskControl : [.maskControl, .maskShift])
    case .zoom: press(forward ? kVK_ANSI_Equal : kVK_ANSI_Minus, .maskCommand)
    }
}

private func press(_ code: Int, _ flags: CGEventFlags) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
    }
}

private func media(_ code: Int32) {
    for (state, flags) in [(0xA, 0xA00), (0xB, 0xB00)] {
        NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(flags)),
                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                           data1: Int(code) << 16 | state << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
    }
}

private func missionControl(_ arguments: [String]) {
    let options = NSWorkspace.OpenConfiguration()
    options.arguments = arguments
    options.createsNewApplicationInstance = true
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Mission Control.app"),
                                       configuration: options)
}
