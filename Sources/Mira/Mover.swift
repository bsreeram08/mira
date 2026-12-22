import AppKit
import ApplicationServices
import LayoutCore

/// Moves other apps' windows through the Accessibility API.
final class Mover {
    /// What we did to a window last. Some apps round their size (terminals) or have a minimum size, so the
    /// window may not end up exactly where we asked. `target` is where we asked for, `actual` what we got.
    private struct Record {
        let window: AXUIElement
        let target, actual, original: CGRect
    }
    private var records: [Record] = []

    /// Moves the app's focused window. Returns a problem to show the user, or nil if it worked.
    func perform(_ move: WindowMove, pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "This app"

        guard let window = element(app, kAXFocusedWindowAttribute) ?? element(app, kAXMainWindowAttribute) else {
            var ignored: CFTypeRef?
            let error = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &ignored)
            log("couldn't get \(name)'s window: AXError \(error.rawValue)")
            return error == .apiDisabled || !AXIsProcessTrusted()
                ? "macOS hasn't allowed Mira to move \(name)'s windows."
                : "\(name) has no window that can be moved."
        }
        if flag(window, "AXFullScreen") == true {
            // A window in its own full-screen Space can't be moved, so bring it back out first.
            AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
            return nil
        }
        guard let frame = frame(of: window) else { return "Couldn't read \(name)'s window position." }

        let last = records.first { CFEqual($0.window, window) && isNear($0.actual, frame) }
        let position = last?.target ?? frame
        guard var target = destination(of: position, move, areas: Self.areas()) else { return "No display found." }
        if move == .fill, let last, isNear(position, target) { target = last.original }

        set(target, on: window, app: app)
        guard let actual = self.frame(of: window) else { return "Couldn't move \(name)'s window." }
        records.removeAll { CFEqual($0.window, window) }
        records.append(Record(window: window, target: target, actual: actual, original: last?.original ?? frame))
        if records.count > 100 { records.removeFirst() }

        let stuck = isNear(actual, frame) && !isNear(frame, target) && last?.target != target
        return stuck ? "\(name) didn't let its window be moved." : nil
    }

    static func areas() -> [Area] {
        // AppKit measures up from the main display's bottom left; Accessibility measures down from its top left.
        guard let mainHeight = NSScreen.screens.first?.frame.height else { return [] }
        func flip(_ r: CGRect) -> CGRect {
            CGRect(x: r.minX, y: mainHeight - r.maxY, width: r.width, height: r.height)
        }
        return NSScreen.screens.map { Area(frame: flip($0.frame), usable: flip($0.visibleFrame)) }
    }

    private func set(_ target: CGRect, on window: AXUIElement, app: AXUIElement) {
        // Some apps animate every change while this is on, which leaves the window in the wrong place.
        let enhanced = "AXEnhancedUserInterface"
        let wasEnhanced = flag(app, enhanced) == true
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanTrue) } }

        // Size is set twice because macOS limits it to the display the window is on at the time.
        var origin = target.origin, size = target.size
        let sizeValue = AXValueCreate(.cgSize, &size)!
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
    }

    private func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = read(parent, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func flag(_ element: AXUIElement, _ attribute: String) -> Bool? {
        read(element, attribute) as? Bool
    }

    func frame(of window: AXUIElement) -> CGRect? {
        guard let position = read(window, kAXPositionAttribute), let size = read(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var result = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &result.origin),
              AXValueGetValue(size as! AXValue, .cgSize, &result.size) else { return nil }
        return result
    }
}
