import Foundation

public struct LayoutError: Error, CustomStringConvertible, Equatable {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// Identifies a physical screen. macOS display IDs can change, so they are never saved.
public struct ScreenIdentity: Codable, Hashable {
    public var vendor, model, serial: UInt32
    public init(vendor: UInt32, model: UInt32, serial: UInt32) {
        self.vendor = vendor
        self.model = model
        self.serial = serial
    }
}

public struct Mode: Codable, Equatable {
    public var width, height, pixelWidth, pixelHeight: Int
    public var refreshRate: Double
    public init(width: Int, height: Int, pixelWidth: Int, pixelHeight: Int, refreshRate: Double) {
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
    }
    public func matches(_ other: Mode) -> Bool {
        width == other.width && height == other.height
            && pixelWidth == other.pixelWidth && pixelHeight == other.pixelHeight
            && abs(refreshRate - other.refreshRate) < 0.5
    }
}

/// One screen in a layout. The main display is the one at (0, 0); y grows downwards.
public struct Screen: Codable, Equatable {
    public var identity: ScreenIdentity
    public var builtin: Bool
    public var x, y: Int
    public var rotation: Int
    public var mode: Mode
    public init(identity: ScreenIdentity, builtin: Bool, x: Int, y: Int, rotation: Int = 0, mode: Mode) {
        self.identity = identity
        self.builtin = builtin
        self.x = x
        self.y = y
        self.rotation = rotation
        self.mode = mode
    }
    public var isMain: Bool { x == 0 && y == 0 }
}

public enum Side: String, CaseIterable { case left, right, above, below }
public enum Which: String, CaseIterable { case builtin, external }

/// Splits a two-screen setup into the built-in and the external screen.
func pair(_ screens: [Screen]) throws -> (builtin: Screen, external: Screen) {
    guard screens.count == 2,
          let builtin = screens.first(where: { $0.builtin }),
          let external = screens.first(where: { !$0.builtin })
    else {
        throw LayoutError("This needs the built-in display and exactly one external display. "
            + "For other setups, arrange them in System Settings and save them as a layout.")
    }
    return (builtin, external)
}

/// Puts the external screen on one side of the built-in one, keeping the same main display.
/// Left and right line up the bottom edges; above and below are centred.
public func place(_ screens: [Screen], _ side: Side) throws -> [Screen] {
    var (builtin, external) = try pair(screens)
    guard builtin.rotation == 0, external.rotation == 0 else {
        throw LayoutError("Rotated displays can't be placed automatically. Arrange them in System Settings and save them as a layout.")
    }
    let main: Which = external.isMain ? .external : .builtin
    builtin.x = 0
    builtin.y = 0
    switch side {
    case .left:
        external.x = -external.mode.width
        external.y = builtin.mode.height - external.mode.height
    case .right:
        external.x = builtin.mode.width
        external.y = builtin.mode.height - external.mode.height
    case .above:
        external.x = (builtin.mode.width - external.mode.width) / 2
        external.y = -external.mode.height
    case .below:
        external.x = (builtin.mode.width - external.mode.width) / 2
        external.y = builtin.mode.height
    }
    return try makeMain([builtin, external], main)
}

/// Makes one screen the main display without moving the screens relative to each other.
public func makeMain(_ screens: [Screen], _ which: Which) throws -> [Screen] {
    let (builtin, external) = try pair(screens)
    let main = which == .builtin ? builtin : external
    return screens.map {
        var screen = $0
        screen.x -= main.x
        screen.y -= main.y
        return screen
    }
}

/// Checks that a layout fits the connected screens exactly.
public func check(_ layout: [Screen], against connected: [Screen]) throws {
    let wanted = layout.map(\.identity), present = connected.map(\.identity)
    guard Set(wanted).count == wanted.count, Set(present).count == present.count else {
        throw LayoutError("Two connected displays report the same model and serial number, so they can't be told apart.")
    }
    guard Set(wanted) == Set(present) else {
        throw LayoutError("This layout was saved with a different set of displays connected.")
    }
    for screen in layout
    where connected.first(where: { $0.identity == screen.identity })?.rotation != screen.rotation {
        throw LayoutError("A display's rotation has changed since this layout was saved. "
            + "Rotate it back in System Settings first.")
    }
}

/// Turns "LG Left" into "lg-left". Names become file names and script text, so only safe characters pass.
public func slug(_ name: String) throws -> String {
    let result = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        .split(separator: " ").joined(separator: "-")
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_")
    guard let first = result.first, first != "-", result.count <= 50, result.allSatisfy(allowed.contains) else {
        throw LayoutError("Use letters, numbers, spaces, '-' and '_' in layout names (50 characters at most).")
    }
    return result
}
