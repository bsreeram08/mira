import AppKit
import LayoutCore

/// Handles any mouse's side buttons and wheel. Changing mouse events needs the same permission as moving windows.
final class Mouse {
    private let lock = NSLock()
    private var settings = MouseSettings()
    private var tap: CFMachPort?
    private var loop: CFRunLoop?
    private var monitor: Any?
    private var thumb = StepCounter()
    private let scroller = Scroller()
    private let act: (MouseAction) -> Void
    private let turn: (ThumbWheelUse, Bool) -> Void
    var isRunning: Bool { tap != nil }

    /// Both are called on the main thread. `turn` gets one call per thumb wheel step, with true for forward.
    init(act: @escaping (MouseAction) -> Void, turn: @escaping (ThumbWheelUse, Bool) -> Void) {
        self.act = act
        self.turn = turn
    }

    /// Reports each extra button press that Mira didn't handle. This works without permission, so it shows
    /// whether the buttons reach the Mac at all.
    func watch(_ report: @escaping (Int) -> Void) {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .otherMouseDown) { report($0.buttonNumber) }
    }

    func update(_ new: MouseSettings) {
        let old = lock.withLock { () -> MouseSettings in
            defer { settings = new }
            return settings
        }
        if old.changesScrolling != new.changesScrolling { stop() }
        startIfNeeded()
    }

    func startIfNeeded() {
        guard tap == nil else { return }
        let wanted = lock.withLock { settings }
        guard wanted[.back] != .none || wanted[.forward] != .none || wanted.changesScrolling else { return }

        // Only ask for wheel events when they're needed, so scrolling isn't touched otherwise.
        var types: [CGEventType] = [.otherMouseDown, .otherMouseUp]
        if wanted.changesScrolling { types.append(.scrollWheel) }
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let new = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, context in
            Unmanaged<Mouse>.fromOpaque(context!).takeUnretainedValue().handle(type, event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = new
        let source = CFMachPortCreateRunLoopSource(nil, new, 0)!

        // Its own thread, so a slow app being moved never makes the mouse lag.
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [unowned self] in
            loop = CFRunLoopGetCurrent()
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
        loop = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .scrollWheel:
            let wanted = lock.withLock { settings }
            guard let turned = adjustWheel(event, wanted) else {
                // Trackpads are already smooth, and apps expect plain steps when zooming with ⌘ or ⌃.
                guard wanted.smoothScroll, event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0,
                      event.flags.isDisjoint(with: [.maskCommand, .maskControl]) else { return pass }
                let distance = Double(wanted.scrollSpeed) * 10
                scroller.add(down: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) * distance,
                             across: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2) * distance,
                             flags: event.flags, glide: Double(wanted.scrollGlide) * 0.025)
                return nil
            }
            let steps = thumb.add(turned, size: 3)
            if steps != 0 {
                DispatchQueue.main.async { for _ in 0..<abs(steps) { self.turn(wanted.thumbWheel, steps > 0) } }
            }
            return nil
        case .otherMouseDown, .otherMouseUp:
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            let action = lock.withLock { settings }.action(forButton: button)
            guard action != .none else { return pass }
            if type == .otherMouseDown {
                log("mouse: button \(button + 1) -> \(action.rawValue)")
                DispatchQueue.main.async { self.act(action) }
            }
            return nil
        default:
            return pass
        }
    }
}
