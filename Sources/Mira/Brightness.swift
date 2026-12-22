import CoreGraphics
import Foundation
import IOKit

/// Reads and sets display brightness, from 0 to 1. Apple has no public API for either kind of display, so this looks
/// its functions up while running and simply reports no brightness if macOS ever drops them.
/// External displays take DDC, the standard monitor control messages. These are slow: call this off the main thread.
enum Brightness {
    private static func function<T>(_ library: String, _ name: String, as type: T.Type) -> T? {
        guard let handle = dlopen(library, RTLD_LAZY), let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    // MARK: Built-in display

    private static let services = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let getBuiltin = function(services, "DisplayServicesGetBrightness",
        as: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let setBuiltin = function(services, "DisplayServicesSetBrightness",
        as: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)

    private static func builtinDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static func builtin() -> Double? {
        var value: Float = 0
        guard let id = builtinDisplay(), let get = getBuiltin, get(id, &value) == 0 else { return nil }
        return Double(value)
    }

    static func setBuiltin(_ value: Double) -> Bool {
        guard let id = builtinDisplay(), let set = setBuiltin else { return false }
        return set(id, Float(value)) == 0
    }

    // MARK: External display

    private static let ioKit = "/System/Library/Frameworks/IOKit.framework/IOKit"
    private static let create = function(ioKit, "IOAVServiceCreateWithService",
        as: (@convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?).self)
    private static let write = function(ioKit, "IOAVServiceWriteI2C",
        as: (@convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn).self)
    private static let read = function(ioKit, "IOAVServiceReadI2C",
        as: (@convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn).self)

    /// The external display's control channel, only when there is exactly one, so the wrong one is never changed.
    private static func external() -> CFTypeRef? {
        var iterator: io_iterator_t = 0
        guard let create, IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"),
                                                       &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var found: [CFTypeRef] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let location = IORegistryEntryCreateCFProperty(service, "Location" as CFString, nil, 0)?
                .takeRetainedValue() as? String
            if location == "External", let channel = create(nil, service)?.takeRetainedValue() { found.append(channel) }
        }
        return found.count == 1 ? found[0] : nil
    }

    private static func send(_ message: [UInt8], to channel: CFTypeRef) -> Bool {
        guard let write else { return false }
        var bytes = message + [message.reduce(0x6E ^ 0x51, ^)]
        // Monitors often miss a message, so each goes twice, as other brightness apps do.
        var sent = false
        for _ in 0..<2 {
            usleep(10_000)
            if write(channel, 0x37, 0x51, &bytes, UInt32(bytes.count)) == kIOReturnSuccess { sent = true }
        }
        return sent
    }

    /// Current and highest brightness, in the monitor's own units.
    private static func externalLevel(_ channel: CFTypeRef) -> (now: Int, max: Int)? {
        for _ in 0..<4 {
            guard send([0x82, 0x01, 0x10], to: channel), let read else { return nil }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: 11)
            guard read(channel, 0x37, 0x51, &reply, 11) == kIOReturnSuccess,
                  reply[2] == 0x02, reply[3] == 0, reply[4] == 0x10,
                  reply[..<10].reduce(0x50, ^) == reply[10] else { continue }
            let highest = Int(reply[6]) << 8 | Int(reply[7])
            if highest > 0 { return (Int(reply[8]) << 8 | Int(reply[9]), highest) }
        }
        return nil
    }

    static func externalValue() -> Double? {
        external().flatMap(externalLevel).map { Double($0.now) / Double($0.max) }
    }

    static func setExternal(_ value: Double) -> Bool {
        guard let channel = external(), let highest = externalLevel(channel)?.max else { return false }
        let level = Int((min(max(value, 0), 1) * Double(highest)).rounded())
        return send([0x84, 0x03, 0x10, UInt8(level >> 8), UInt8(level & 0xFF)], to: channel)
    }
}
