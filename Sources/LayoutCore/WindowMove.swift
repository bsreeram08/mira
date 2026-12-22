import CoreGraphics

/// One display: its whole area, and the part not covered by the menu bar or Dock.
/// Coordinates are the Accessibility API's: (0, 0) is the main display's top left and y grows downwards.
public struct Area: Equatable {
    public var frame, usable: CGRect
    public init(frame: CGRect, usable: CGRect) {
        self.frame = frame
        self.usable = usable
    }
}

public enum WindowMove: String, CaseIterable {
    case left, right, up, down
    /// The left half of the current display. Unlike `left`, it never moves on to another display.
    case leftSide = "left-side"
    case fill
}

public func isNear(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 4) -> Bool {
    abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
        && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
}

/// Works out where a window should go. An arrow snaps the window to that half of its display; if it is
/// already there, it carries on to the display on that side, arriving at the nearest half.
public func destination(of window: CGRect, _ move: WindowMove, areas: [Area]) -> CGRect? {
    guard let current = area(containing: window, in: areas) else { return nil }
    switch move {
    case .fill: return current.usable
    case .leftSide: return half(of: current.usable, .left)
    case .left, .right, .up, .down:
        let here = half(of: current.usable, move)
        guard isNear(window, here), let next = neighbour(of: current, move, in: areas) else { return here }
        return half(of: next.usable, opposite(move))
    }
}

/// The display holding most of the window, or the closest one if it is off-screen.
func area(containing window: CGRect, in areas: [Area]) -> Area? {
    func overlap(_ area: Area) -> CGFloat {
        let shared = area.frame.intersection(window)
        return shared.isNull ? 0 : shared.width * shared.height
    }
    func distance(_ area: Area) -> CGFloat {
        hypot(area.frame.midX - window.midX, area.frame.midY - window.midY)
    }
    guard let best = areas.max(by: { overlap($0) < overlap($1) }) else { return nil }
    return overlap(best) > 0 ? best : areas.min { distance($0) < distance($1) }
}

private func opposite(_ move: WindowMove) -> WindowMove {
    switch move {
    case .left: return .right
    case .right: return .left
    case .up: return .down
    case .down: return .up
    case .leftSide, .fill: return move
    }
}

private func half(of r: CGRect, _ move: WindowMove) -> CGRect {
    let w = (r.width / 2).rounded(.down), h = (r.height / 2).rounded(.down)
    switch move {
    case .left, .leftSide: return CGRect(x: r.minX, y: r.minY, width: w, height: r.height)
    case .right: return CGRect(x: r.minX + w, y: r.minY, width: r.width - w, height: r.height)
    case .up: return CGRect(x: r.minX, y: r.minY, width: r.width, height: h)
    case .down: return CGRect(x: r.minX, y: r.minY + h, width: r.width, height: r.height - h)
    case .fill: return r
    }
}

/// The closest display on that side which lines up with this one at least partly.
private func neighbour(of current: Area, _ move: WindowMove, in areas: [Area]) -> Area? {
    let from = current.frame
    func gap(_ to: CGRect) -> CGFloat {
        switch move {
        case .left: return from.minX - to.maxX
        case .right: return to.minX - from.maxX
        case .up: return from.minY - to.maxY
        case .down: return to.minY - from.maxY
        case .leftSide, .fill: return -.infinity
        }
    }
    func linesUp(_ to: CGRect) -> Bool {
        move == .left || move == .right
            ? min(from.maxY, to.maxY) > max(from.minY, to.minY)
            : min(from.maxX, to.maxX) > max(from.minX, to.minX)
    }
    return areas.filter { $0 != current && gap($0.frame) > -2 && linesUp($0.frame) }
        .min { gap($0.frame) < gap($1.frame) }
}
