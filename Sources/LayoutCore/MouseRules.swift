import CoreGraphics

public enum SideAction: String, CaseIterable {
    case back, forward, missionControl, none
    public var title: String {
        switch self {
        case .back: return "Back"
        case .forward: return "Forward"
        case .missionControl: return "Mission Control"
        case .none: return "Leave alone"
        }
    }
}

public struct MouseSettings: Equatable {
    /// Buttons count from 0, so the two side buttons are 3 and 4.
    public var button4: SideAction = .back
    public var button5: SideAction = .forward
    public var reverseWheel = false
    public init() {}

    public func action(for button: Int64) -> SideAction {
        switch button {
        case 3: return button4
        case 4: return button5
        default: return .none
        }
    }
}

/// Reverses a mouse wheel step. Trackpads send continuous events, which are left alone.
public func reverseWheel(_ event: CGEvent) {
    guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return }
    let lines: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2]
    let points: [CGEventField] = [.scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2]
    let fixed: [CGEventField] = [.scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2]
    // Read everything first: setting the line amount makes macOS recalculate the other two.
    let old = (lines.map(event.getIntegerValueField), points.map(event.getIntegerValueField),
               fixed.map(event.getDoubleValueField))
    for i in 0..<2 {
        event.setIntegerValueField(lines[i], value: -old.0[i])
        event.setIntegerValueField(points[i], value: -old.1[i])
        event.setDoubleValueField(fixed[i], value: -old.2[i])
    }
}
