import AppKit
import LayoutCore

/// Handles the mouse's side buttons and wheel. Changing mouse events needs the same permission as moving windows.
final class Mouse {
    private let lock = NSLock()
    private var settings = MouseSettings()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var loop: CFRunLoop?
    private var monitor: Any?
    var isRunning: Bool { tap != nil }

    /// Reports each extra button press. macOS lets apps see mouse clicks without permission, so this shows
    /// whether the buttons reach the Mac at all.
    func watch(_ report: @escaping (Int) -> Void) {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .otherMouseDown) { report($0.buttonNumber) }
    }

    func update(_ new: MouseSettings) {
        let old = lock.withLock { () -> MouseSettings in
            defer { settings = new }
            return settings
        }
        if old.reverseWheel != new.reverseWheel { stop() }
        startIfNeeded()
    }

    func startIfNeeded() {
        guard tap == nil else { return }
        let wanted = lock.withLock { settings }
        guard wanted.button4 != .none || wanted.button5 != .none || wanted.reverseWheel else { return }

        // Only ask for wheel events when they're needed, so scrolling isn't touched otherwise.
        var types: [CGEventType] = [.otherMouseDown, .otherMouseUp]
        if wanted.reverseWheel { types.append(.scrollWheel) }
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let new = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, context in
            Unmanaged<Mouse>.fromOpaque(context!).takeUnretainedValue().handle(type, event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = new
        let source = CFMachPortCreateRunLoopSource(nil, new, 0)!
        self.source = source

        // Its own thread, so a slow app being moved never makes the mouse lag.
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            self?.loop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        log("mouse: side buttons on")
    }

    private func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFMachPortInvalidate(tap)
        if let loop { CFRunLoopStop(loop) }
        self.tap = nil
        source = nil
        loop = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .scrollWheel:
            reverseWheel(event)
            return pass
        case .otherMouseDown, .otherMouseUp:
            let action = lock.withLock { settings }.action(for: event.getIntegerValueField(.mouseEventButtonNumber))
            guard action != .none else { return pass }
            if type == .otherMouseDown { DispatchQueue.main.async { Self.perform(action) } }
            return nil
        default:
            return pass
        }
    }

    private static func perform(_ action: SideAction) {
        log("mouse: \(action.rawValue)")
        switch action {
        case .back: press(33)    // ⌘[
        case .forward: press(30) // ⌘]
        case .missionControl:
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
        case .none: break
        }
    }

    private static func press(_ code: CGKeyCode) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
