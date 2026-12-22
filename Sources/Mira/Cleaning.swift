import AppKit
import SwiftUI

/// Ignores the keyboard while it is being wiped. Key presses are dropped unread. The mouse still works, and the
/// keyboard comes back by itself after five minutes or if Mira stops for any reason.
@MainActor
final class Cleaning {
    static let minutes = 5
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var window: NSWindow?
    private var timer: Timer?

    /// Returns false if macOS doesn't allow it.
    func start() -> Bool {
        guard tap == nil else { return true }
        // Key down, key up, modifier keys, and 14, the media and brightness keys.
        let mask: CGEventMask = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue,
                                 CGEventType.flagsChanged.rawValue, 14].reduce(0) { $0 | (1 << $1) }
        guard let new = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, context in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                let me = Unmanaged<Cleaning>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated { if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) } }
                return Unmanaged.passUnretained(event)
            }
            return nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = new
        source = CFMachPortCreateRunLoopSource(nil, new, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        timer = Timer.scheduledTimer(withTimeInterval: Double(Self.minutes * 60), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        showWindow()
        log("cleaning: keyboard locked")
        return true
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        timer?.invalidate()
        window?.close()
        window = nil
        log("cleaning: keyboard unlocked")
    }

    private func showWindow() {
        let view = VStack(spacing: 14) {
            Image(systemName: "keyboard").font(.system(size: 40))
            Text("Keyboard locked").font(.title2.bold())
            Text("Wipe away. It unlocks by itself after \(Self.minutes) minutes.\nThe power and Touch ID button still works.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Unlock Keyboard") { [weak self] in self?.stop() }.controlSize(.large)
        }.padding(32)
        let new = NSWindow(contentViewController: NSHostingController(rootView: view))
        new.styleMask = [.titled]
        new.title = "Mira"
        new.level = .screenSaver
        new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        new.isReleasedWhenClosed = false
        new.center()
        new.orderFrontRegardless()
        window = new
    }
}
