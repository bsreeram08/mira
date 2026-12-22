import Foundation

/// Spreads wheel steps over time: each frame covers part of the distance left, so scrolling starts fast and eases out.
public struct SmoothScroll {
    private struct Axis {
        var left = 0.0, fraction = 0.0

        mutating func add(_ distance: Double) {
            if distance * left < 0 { (left, fraction) = (0, 0) } // Turning back stops the old movement at once.
            left += distance
        }

        /// Whole pixels to move now. Parts of a pixel are kept for the next frame.
        mutating func step(_ share: Double) -> Int {
            var move = left * share
            if abs(left) < 0.5 { move = left }
            left -= move
            fraction += move
            let pixels = left == 0 ? fraction.rounded() : fraction.rounded(.towardZero)
            fraction = left == 0 ? 0 : fraction - pixels
            return Int(pixels)
        }
    }
    private var down = Axis(), across = Axis()
    public init() {}

    public var isMoving: Bool { down.left != 0 || across.left != 0 }

    public mutating func add(down: Double, across: Double) {
        self.down.add(down)
        self.across.add(across)
    }

    /// `glide` is roughly how long the movement takes to fade, in seconds.
    public mutating func frame(after seconds: Double, glide: Double) -> (down: Int, across: Int) {
        let share = 1 - exp(-seconds / max(glide, 0.001))
        return (down.step(share), across.step(share))
    }
}
