import AppKit
import ApplicationServices
import LayoutCore

/// Types text where the cursor is. It doesn't go through the clipboard, so what was copied stays there.
func typeText(_ text: String) {
    for piece in typingPieces(text) {
        let units = Array(piece.utf16)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            event?.flags = [] // A modifier still held would turn the text into shortcuts.
            event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event?.post(tap: .cghidEventTap)
        }
        usleep(4000) // Some apps drop text that arrives all at once.
    }
}

enum Cursor {
    case text, none
    /// The app doesn't say, as many web-based ones don't.
    case unknown
}

/// Electron apps only say where the cursor is once asked to.
func askToDescribeItself(_ app: NSRunningApplication) {
    let element = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(element, 0.2)
    AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
}

func cursor(in app: NSRunningApplication) -> Cursor {
    let element = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(element, 0.5)
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
          let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
        return app.bundleIdentifier == "com.apple.finder" ? .none : .unknown
    }
    let field = focused as! AXUIElement
    var role: CFTypeRef?
    AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role)
    let name = role as? String ?? ""
    if [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(name) { return .text }
    // A list or button has no cursor. Web pages and groups may hold an editor they don't describe.
    return [kAXGroupRole, "AXWebArea", kAXUnknownRole, ""].contains(name) ? .unknown : .none
}
