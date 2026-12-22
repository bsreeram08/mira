import Foundation
import IOKit.hid
import LayoutCore

/// What a connected Logitech mouse can do and how it is set right now.
struct LogitechState: Equatable {
    var name = "Logitech mouse"
    var battery: Int?
    var charging = false
    var speed: Int?
    var speeds: ClosedRange<Int>?
    var speedStep = 50
    var wheelMode: WheelMode?
    var wheelForce = 20
    var hasGestureButton = false
    var hasWheelButton = false
}

/// Talks to a Logitech mouse over Bluetooth using HID++ 2.0, Logitech's protocol for its own settings.
/// Everything here runs on one background thread.
final class Logitech {
    enum Event {
        case state(LogitechState?)
        case action(MouseAction)
    }
    private enum Feature: UInt16, CaseIterable {
        case battery = 0x1000, buttons = 0x1B04, smartShift = 0x2110, pointer = 0x2201
    }
    private static let gestureButton: UInt16 = 0xC3, wheelButton: UInt16 = 0xC4
    private static let replyMode = CFRunLoopMode("in.sreerams.mira.hid-reply" as CFString)

    private let report: (Event) -> Void
    private var loop: CFRunLoop!
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var features: [Feature: UInt8] = [:]
    private var replies: [[UInt8]] = []
    private var settings = MouseSettings()
    private var state = LogitechState()
    private var gesture = GestureTracker()
    private var wheelButtonDown = false

    /// `report` is called on the background thread.
    init(report: @escaping (Event) -> Void) {
        self.report = report
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [unowned self] in
            loop = CFRunLoopGetCurrent()
            // Keeps the loop alive while no mouse is connected.
            let idle = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 3600, 3600, 0, 0) { _ in }
            CFRunLoopAddTimer(loop, idle, .defaultMode)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "Logitech"
        thread.start()
        ready.wait()
    }

    private func onThread(_ work: @escaping () -> Void) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue, work)
        CFRunLoopWakeUp(loop)
    }

    /// Safe to call again: does nothing once it is running.
    func start() { onThread { self.open() } }

    func update(_ new: MouseSettings) {
        onThread {
            let old = self.settings
            self.settings = new
            if self.device != nil, old != new { self.apply(old: old) }
        }
    }

    func readBattery() {
        onThread {
            guard self.device != nil else { return }
            self.updateBattery()
            self.report(.state(self.state))
        }
    }

    // MARK: Connecting

    private func open() {
        guard manager == nil else { return }
        let new = IOHIDManagerCreate(nil, IOOptionBits(kIOHIDOptionsTypeNone))
        // Usage 0xFF43/0x0202 is Logitech's settings channel on Bluetooth mice.
        IOHIDManagerSetDeviceMatching(new, [kIOHIDVendorIDKey: 0x046D, kIOHIDDeviceUsagePageKey: 0xFF43,
                                            kIOHIDDeviceUsageKey: 0x0202] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(new, { context, _, _, device in
            Unmanaged<Logitech>.fromOpaque(context!).takeUnretainedValue().connected(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(new, { context, _, _, device in
            Unmanaged<Logitech>.fromOpaque(context!).takeUnretainedValue().disconnected(device)
        }, context)
        IOHIDManagerScheduleWithRunLoop(new, loop, CFRunLoopMode.defaultMode.rawValue)
        manager = new
    }

    private func connected(_ new: IOHIDDevice) {
        guard device == nil else { return }
        let name = IOHIDDeviceGetProperty(new, kIOHIDProductKey as CFString) as? String ?? "Logitech mouse"
        let status = IOHIDDeviceOpen(new, IOOptionBits(kIOHIDOptionsTypeNone))
        guard status == kIOReturnSuccess else {
            return log("logitech: couldn't open \(name): \(String(UInt32(bitPattern: status), radix: 16))")
        }
        device = new
        IOHIDDeviceRegisterInputReportCallback(new, buffer, 64, { context, _, _, _, _, bytes, count in
            let message = Array(UnsafeBufferPointer(start: bytes, count: count))
            Unmanaged<Logitech>.fromOpaque(context!).takeUnretainedValue().received(message)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(new, loop, CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceScheduleWithRunLoop(new, loop, Self.replyMode.rawValue)

        features = [:]
        for feature in Feature.allCases {
            let id = [UInt8(feature.rawValue >> 8), UInt8(feature.rawValue & 0xFF)]
            if let reply = ask(0, 0, id), reply[0] != 0 { features[feature] = reply[0] }
        }
        state = LogitechState(name: name)
        readState()
        log("logitech: connected \(state), features "
            + features.map { "\($0)=\($1)" }.sorted().joined(separator: " "))
        apply(old: nil)
    }

    private func disconnected(_ old: IOHIDDevice) {
        guard let device, CFEqual(device, old) else { return }
        self.device = nil
        gesture = GestureTracker()
        wheelButtonDown = false
        log("logitech: \(state.name) disconnected")
        report(.state(nil))
    }

    // MARK: Messages

    /// Sends a request and waits briefly for its answer. Runs only the reply mode, so nothing else can interrupt.
    private func ask(_ feature: UInt8, _ function: UInt8, _ values: [UInt8] = []) -> [UInt8]? {
        guard let device else { return nil }
        let call = function << 4 | 0x0A // The low half marks answers to us, as opposed to other apps.
        let message = [0x11, 0xFF, feature, call] + values + [UInt8](repeating: 0, count: 16 - values.count)
        replies = []
        let status = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0x11, message, message.count)
        guard status == kIOReturnSuccess else {
            log("logitech: couldn't send \(feature)/\(function): \(String(UInt32(bitPattern: status), radix: 16))")
            return nil
        }
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline {
            CFRunLoopRunInMode(Self.replyMode, 0.05, true)
            if let reply = replies.first(where: { $0[2] == feature && $0[3] == call }) { return Array(reply[4...]) }
            if let error = replies.first(where: { $0[2] == 0xFF && $0[3] == feature && $0[4] == call }) {
                log("logitech: request \(feature)/\(function) refused, error \(error[5])")
                return nil
            }
        }
        log("logitech: no answer to \(feature)/\(function)")
        return nil
    }

    private func ask(_ feature: Feature, _ function: UInt8, _ values: [UInt8] = []) -> [UInt8]? {
        features[feature].flatMap { ask($0, function, values) }
    }

    private func received(_ message: [UInt8]) {
        guard message.count >= 20, message[0] == 0x11 else { return }
        if message[3] & 0x0F != 0 || message[2] == 0xFF { return replies.append(message) }
        // Not an answer, so it's the mouse telling us something.
        let event = message[3] >> 4, data = Array(message[4...])
        func number(_ i: Int) -> Int { Int(Int16(bitPattern: UInt16(data[i]) << 8 | UInt16(data[i + 1]))) }
        guard let source = Feature.allCases.first(where: { features[$0] == message[2] }) else { return }
        switch (source, event) {
        case (.buttons, 0):
            let held = stride(from: 0, to: 8, by: 2).map { UInt16(data[$0]) << 8 | UInt16(data[$0 + 1]) }
            if let input = gesture.button(down: held.contains(Self.gestureButton)) { send(input) }
            let wheelButton = held.contains(Self.wheelButton)
            if wheelButton, !wheelButtonDown { send(.wheelButton) }
            wheelButtonDown = wheelButton
        case (.buttons, 1):
            // A fifth of an inch, whatever the pointer speed.
            let distance = max((state.speed ?? 1000) / 5, 40)
            if let input = gesture.move(dx: number(0), dy: number(2), distance: distance) { send(input) }
        case (.battery, 0):
            setBattery(data)
            report(.state(state))
        default: break
        }
    }

    private func send(_ input: MouseInput) {
        log("logitech: \(input.rawValue) -> \(settings[input].rawValue)")
        report(.action(settings[input]))
    }

    // MARK: Settings

    private func setBattery(_ data: [UInt8]) {
        state.battery = data[0] == 0 ? nil : Int(data[0])
        state.charging = (1...4).contains(data[2])
    }

    private func updateBattery() {
        if let reply = ask(.battery, 0) { setBattery(reply) }
    }

    private func readState() {
        updateBattery()
        if let list = ask(.pointer, 1, [0]).flatMap({ pointerSpeeds(Array($0[1...])) }) {
            (state.speeds, state.speedStep) = (list.range, list.step)
        }
        readSpeed()
        readWheel()
        for i in 0..<(ask(.buttons, 0)?[0] ?? 0) {
            guard let reply = ask(.buttons, 1, [i]), reply[4] & 0x20 != 0 else { continue } // can be handed to us
            let id = UInt16(reply[0]) << 8 | UInt16(reply[1])
            if id == Self.gestureButton { state.hasGestureButton = true }
            if id == Self.wheelButton { state.hasWheelButton = true }
        }
    }

    private func readSpeed() {
        guard let reply = ask(.pointer, 2, [0]) else { return }
        let now = Int(reply[1]) << 8 | Int(reply[2])
        state.speed = now != 0 ? now : Int(reply[3]) << 8 | Int(reply[4])
    }

    private func readWheel() {
        guard let reply = ask(.smartShift, 0) else { return }
        state.wheelMode = reply[0] == 1 ? .free : reply[1] >= 50 ? .clicks : .smart
        if (1..<50).contains(reply[1]) { state.wheelForce = Int(reply[1]) }
    }

    /// Sends what changed, or everything after connecting, because the mouse forgets some of it when it sleeps.
    private func apply(old: MouseSettings?) {
        if let speed = settings.pointerSpeed, speed != state.speed {
            _ = ask(.pointer, 3, [0, UInt8(speed >> 8), UInt8(speed & 0xFF)])
            readSpeed()
            log("logitech: pointer speed \(speed) wanted, mouse says \(state.speed ?? -1)")
        }
        if settings.wheelMode != nil || settings.smartWheelForce != nil,
           old == nil || old?.wheelMode != settings.wheelMode || old?.smartWheelForce != settings.smartWheelForce {
            let force = UInt8(clamping: settings.smartWheelForce ?? state.wheelForce)
            switch settings.wheelMode ?? state.wheelMode ?? .smart {
            case .smart: _ = ask(.smartShift, 1, [2, force, 0])
            case .clicks: _ = ask(.smartShift, 1, [2, 255, 0])
            case .free: _ = ask(.smartShift, 1, [1, 0, 0])
            }
            readWheel()
            log("logitech: main wheel now \(state.wheelMode?.rawValue ?? "?"), \(state.wheelForce)")
        }
        if state.hasGestureButton, old?.usesGestures != settings.usesGestures {
            take(Self.gestureButton, settings.usesGestures, movement: true)
        }
        let wantsWheelButton = settings[.wheelButton] != .none
        if state.hasWheelButton, old.map({ $0[.wheelButton] != .none }) != wantsWheelButton {
            take(Self.wheelButton, wantsWheelButton, movement: false)
        }
        report(.state(state))
    }

    /// Asks the mouse to send a button to us instead of doing its usual job, or gives it back.
    private func take(_ button: UInt16, _ on: Bool, movement: Bool) {
        var flags: UInt8 = on ? 0x03 : 0x02
        if movement { flags |= on ? 0x30 : 0x20 }
        _ = ask(.buttons, 3, [UInt8(button >> 8), UInt8(button & 0xFF), flags, 0, 0])
    }
}
