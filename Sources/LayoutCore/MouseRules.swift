import CoreGraphics

public enum MouseAction: String, Codable, CaseIterable, Identifiable {
    case none, back, forward, missionControl, appWindows, showDesktop, spaceLeft, spaceRight
    case windowLeft, windowRight, windowFill
    case playPause, volumeUp, volumeDown, mute, copy, paste, undo, screenshot
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Leave alone"
        case .back: return "Back"
        case .forward: return "Forward"
        case .missionControl: return "Mission Control"
        case .appWindows: return "App's windows"
        case .showDesktop: return "Show desktop"
        case .spaceLeft: return "Space on the left"
        case .spaceRight: return "Space on the right"
        case .windowLeft: return "Window to left half"
        case .windowRight: return "Window to right half"
        case .windowFill: return "Window fills the screen"
        case .playPause: return "Play or pause"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .mute: return "Mute sound"
        case .copy: return "Copy"
        case .paste: return "Paste"
        case .undo: return "Undo"
        case .screenshot: return "Screenshot of an area"
        }
    }
}

public enum MouseInput: String, Codable, CaseIterable, Identifiable {
    case back, forward
    /// The rest only exist on Logitech mice.
    case wheelButton, gesturePress, gestureUp, gestureDown, gestureLeft, gestureRight
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .back: return "Back side button"
        case .forward: return "Front side button"
        case .wheelButton: return "Button behind the wheel"
        case .gesturePress: return "Thumb button"
        case .gestureUp: return "Hold thumb button, move up"
        case .gestureDown: return "Hold thumb button, move down"
        case .gestureLeft: return "Hold thumb button, move left"
        case .gestureRight: return "Hold thumb button, move right"
        }
    }
    public static let gestures: [MouseInput] = [.gesturePress, .gestureUp, .gestureDown, .gestureLeft, .gestureRight]
}

public enum ThumbWheelUse: String, Codable, CaseIterable {
    case scroll, volume, tabs, zoom
    public var title: String {
        switch self {
        case .scroll: return "Scroll sideways"
        case .volume: return "Volume"
        case .tabs: return "Switch tabs"
        case .zoom: return "Zoom"
        }
    }
}

public enum WheelMode: String, Codable, CaseIterable {
    case smart, clicks, free
    public var title: String {
        switch self {
        case .smart: return "Clicks, spins freely when fast"
        case .clicks: return "Always clicks"
        case .free: return "Always spins freely"
        }
    }
}

public struct MouseSettings: Codable, Equatable {
    public var actions: [MouseInput: MouseAction] = [
        .back: .back, .forward: .forward, .gesturePress: .missionControl, .gestureUp: .missionControl,
        .gestureDown: .appWindows, .gestureLeft: .spaceLeft, .gestureRight: .spaceRight,
    ]
    public var reverseWheel = false
    public var thumbWheel = ThumbWheelUse.scroll
    public var reverseThumbWheel = false
    /// nil means the mouse keeps whatever it is set to.
    public var pointerSpeed: Int?
    public var wheelMode: WheelMode?
    public var smartWheelForce: Int?
    public var smoothScroll = false
    /// How far one wheel step goes, from 1 to 10.
    public var scrollSpeed = 4
    /// How long smooth scrolling glides, from 1 to 10.
    public var scrollGlide = 4
    public init() {}

    /// Anything missing keeps its default, so settings saved by an older Mira still load.
    public init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        func load<T: Decodable>(_ name: CodingKeys, _ value: inout T) throws {
            if let found = try saved.decodeIfPresent(T.self, forKey: name) { value = found }
        }
        try load(.actions, &actions)
        try load(.reverseWheel, &reverseWheel)
        try load(.thumbWheel, &thumbWheel)
        try load(.reverseThumbWheel, &reverseThumbWheel)
        pointerSpeed = try saved.decodeIfPresent(Int.self, forKey: .pointerSpeed)
        wheelMode = try saved.decodeIfPresent(WheelMode.self, forKey: .wheelMode)
        smartWheelForce = try saved.decodeIfPresent(Int.self, forKey: .smartWheelForce)
        try load(.smoothScroll, &smoothScroll)
        try load(.scrollSpeed, &scrollSpeed)
        try load(.scrollGlide, &scrollGlide)
    }

    public subscript(input: MouseInput) -> MouseAction {
        get { actions[input] ?? .none }
        set { actions[input] = newValue }
    }

    /// Buttons count from 0, so the two side buttons are 3 and 4.
    public func action(forButton number: Int64) -> MouseAction {
        switch number {
        case 3: return self[.back]
        case 4: return self[.forward]
        default: return .none
        }
    }

    public var changesScrolling: Bool { smoothScroll || reverseWheel || reverseThumbWheel || thumbWheel != .scroll }
    public var usesGestures: Bool { MouseInput.gestures.contains { self[$0] != .none } }
}

/// Follows the thumb button from press to release. Moving far enough triggers a direction, once per hold;
/// letting go without moving counts as a plain press.
public struct GestureTracker {
    private var held = false, done = false
    private var x = 0, y = 0
    public init() {}

    public mutating func button(down: Bool) -> MouseInput? {
        defer { held = down }
        if down {
            if !held { (x, y, done) = (0, 0, false) }
            return nil
        }
        return held && !done ? .gesturePress : nil
    }

    /// `distance` is how far to move, in the mouse's own counts.
    public mutating func move(dx: Int, dy: Int, distance: Int) -> MouseInput? {
        guard held, !done else { return nil }
        x += dx
        y += dy
        guard max(abs(x), abs(y)) >= distance else { return nil }
        done = true
        return abs(x) > abs(y) ? (x < 0 ? .gestureLeft : .gestureRight) : (y < 0 ? .gestureUp : .gestureDown)
    }
}

/// Turns fine wheel movement into whole steps, keeping the remainder.
public struct StepCounter {
    private var rest = 0
    public init() {}
    public mutating func add(_ amount: Int, size: Int) -> Int {
        if amount.signum() * rest < 0 { rest = 0 }
        rest += amount
        let steps = rest / max(size, 1)
        rest -= steps * max(size, 1)
        return steps
    }
}

/// Reads the mouse's list of pointer speeds: single values, or a step (top bits 111) between two values.
public func pointerSpeeds(_ bytes: [UInt8]) -> (range: ClosedRange<Int>, step: Int)? {
    var values: [Int] = [], step = 0
    for i in stride(from: 0, to: bytes.count - 1, by: 2) {
        let value = Int(bytes[i]) << 8 | Int(bytes[i + 1])
        if value == 0 { break }
        if value >> 13 == 7 { step = value & 0x1FFF } else { values.append(value) }
    }
    guard let low = values.min(), let high = values.max(), low < high else { return nil }
    return (low...high, step > 0 ? step : 50)
}

/// Applies the wheel settings to a scroll event. Returns how far the thumb wheel turned if it is used for something
/// other than scrolling, in which case the event should be dropped. Trackpads send continuous events, which are
/// left alone.
public func adjustWheel(_ event: CGEvent, _ settings: MouseSettings) -> Int? {
    guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return nil }
    let across = Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis2))
    // Shift turns the main wheel sideways, so that isn't the thumb wheel.
    if settings.thumbWheel != .scroll, across != 0, event.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 0,
       !event.flags.contains(.maskShift) {
        return settings.reverseThumbWheel ? -across : across
    }
    reverse(event, [settings.reverseWheel, settings.reverseThumbWheel])
    return nil
}

private func reverse(_ event: CGEvent, _ axes: [Bool]) {
    guard axes.contains(true) else { return }
    let lines: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2]
    let points: [CGEventField] = [.scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2]
    let fixed: [CGEventField] = [.scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2]
    // Read everything first: setting the line amount makes macOS recalculate the other two.
    let old = (lines.map(event.getIntegerValueField), points.map(event.getIntegerValueField),
               fixed.map(event.getDoubleValueField))
    for i in 0..<2 {
        let sign: Int64 = axes[i] ? -1 : 1
        event.setIntegerValueField(lines[i], value: sign * old.0[i])
        event.setIntegerValueField(points[i], value: sign * old.1[i])
        event.setDoubleValueField(fixed[i], value: Double(sign) * old.2[i])
    }
}
