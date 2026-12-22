import CoreGraphics
import Foundation
import LayoutCore

struct Connected {
    let id: CGDirectDisplayID
    let screen: Screen
}

private func attempt(_ result: CGError, _ action: String) throws {
    guard result == .success else { throw LayoutError("macOS refused to \(action) (CGError \(result.rawValue)).") }
}

private func describe(_ mode: CGDisplayMode) -> Mode {
    Mode(width: mode.width, height: mode.height, pixelWidth: mode.pixelWidth,
         pixelHeight: mode.pixelHeight, refreshRate: mode.refreshRate)
}

func connectedDisplays() throws -> [Connected] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    try attempt(CGGetOnlineDisplayList(32, &ids, &count), "list the displays")
    return try ids.prefix(Int(count)).map { id in
        guard CGDisplayIsInMirrorSet(id) == 0 else {
            throw LayoutError("Displays are mirrored. Turn mirroring off first.")
        }
        guard let mode = CGDisplayCopyDisplayMode(id) else {
            throw LayoutError("A connected display is asleep or not ready. Wake it and try again.")
        }
        let bounds = CGDisplayBounds(id)
        return Connected(id: id, screen: Screen(
            identity: ScreenIdentity(vendor: CGDisplayVendorNumber(id), model: CGDisplayModelNumber(id),
                                     serial: CGDisplaySerialNumber(id)),
            builtin: CGDisplayIsBuiltin(id) != 0,
            x: Int(bounds.origin.x), y: Int(bounds.origin.y),
            rotation: Int(CGDisplayRotation(id).rounded()),
            mode: describe(mode)))
    }
}

private func findMode(_ wanted: Mode, on id: CGDirectDisplayID) throws -> CGDisplayMode {
    let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
    let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
    guard let mode = modes.first(where: { $0.isUsableForDesktopGUI() && describe($0).matches(wanted) }) else {
        throw LayoutError("\(wanted.width)x\(wanted.height) at \(Int(wanted.refreshRate.rounded())) Hz "
            + "is no longer available on a display.")
    }
    return mode
}

func apply(_ layout: [Screen]) throws {
    let connected = try connectedDisplays()
    try check(layout, against: connected.map(\.screen))

    // Look everything up before changing anything, so a failure leaves the screens alone.
    let changes = try layout.map { screen in
        let target = connected.first { $0.screen.identity == screen.identity }!
        let mode = target.screen.mode.matches(screen.mode) ? nil : try findMode(screen.mode, on: target.id)
        return (id: target.id, screen: screen, mode: mode)
    }

    var config: CGDisplayConfigRef?
    try attempt(CGBeginDisplayConfiguration(&config), "start changing the displays")
    do {
        for change in changes {
            if let mode = change.mode {
                try attempt(CGConfigureDisplayWithDisplayMode(config, change.id, mode, nil), "change a resolution")
            }
            try attempt(CGConfigureDisplayOrigin(config, change.id, Int32(change.screen.x), Int32(change.screen.y)),
                        "move a display")
        }
    } catch {
        CGCancelDisplayConfiguration(config)
        throw error
    }
    try attempt(CGCompleteDisplayConfiguration(config, .permanently), "apply the layout")

    // macOS can adjust a layout it doesn't like, so confirm what we actually got.
    for _ in 0..<20 {
        if let now = try? connectedDisplays(), layout.allSatisfy({ wanted in
            now.contains {
                $0.screen.identity == wanted.identity && $0.screen.x == wanted.x && $0.screen.y == wanted.y
                    && $0.screen.mode.matches(wanted.mode)
            }
        }) { return }
        usleep(100_000)
    }
    throw LayoutError("macOS changed the layout after it was applied. Run 'display-layouts show' to see the result.")
}
