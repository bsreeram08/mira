import CoreAudio
import Foundation

struct AudioOutput: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
}

enum Sound {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain)
        -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func get<T>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var address = address, value = initial, size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }

    private static func set<T>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T) -> Bool {
        var address = address, value = value
        return withUnsafePointer(to: &value) {
            AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), $0)
        } == noErr
    }

    static func outputs() -> [AudioOutput] {
        var list = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            // Skips microphones and the private devices apps create.
            guard get(id, address(kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput), UInt32(0)) == 1,
                  let name = get(id, address(kAudioObjectPropertyName), nil as Unmanaged<CFString>?) ?? nil else { return nil }
            return AudioOutput(id: id, name: name.takeRetainedValue() as String)
        }
    }

    static func currentOutput() -> AudioDeviceID {
        get(system, address(kAudioHardwarePropertyDefaultOutputDevice), AudioDeviceID(0)) ?? 0
    }

    static func setOutput(_ id: AudioDeviceID) -> Bool {
        set(system, address(kAudioHardwarePropertyDefaultOutputDevice), id)
    }

    private static func microphone() -> AudioDeviceID? {
        let id = get(system, address(kAudioHardwarePropertyDefaultInputDevice), AudioDeviceID(0))
        return id == 0 ? nil : id
    }

    /// nil when the current microphone has no mute switch.
    static func microphoneMuted() -> Bool? {
        guard let id = microphone() else { return nil }
        var mute = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput), settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(id, &mute, &settable) == noErr, settable.boolValue else { return nil }
        return get(id, mute, UInt32(0)).map { $0 == 1 }
    }

    /// True only if the microphone confirms the change.
    static func setMicrophoneMuted(_ muted: Bool) -> Bool {
        guard let id = microphone(),
              set(id, address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput), UInt32(muted ? 1 : 0))
        else { return false }
        return microphoneMuted() == muted
    }
}
