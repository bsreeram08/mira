import CoreGraphics
import Foundation
import LayoutCore

/// Plays wheel steps back as smooth, trackpad-like scrolling.
final class Scroller {
    private let queue = DispatchQueue(label: "in.sreerams.mira.scroll", qos: .userInteractive)
    private var scroll = SmoothScroll()
    private var timer: DispatchSourceTimer?
    private var last = DispatchTime.now()
    private var flags: CGEventFlags = []
    private var glide = 0.1

    func add(down: Double, across: Double, flags: CGEventFlags, glide: Double) {
        queue.async { [self] in
            (self.flags, self.glide) = (flags, glide)
            scroll.add(down: down, across: across)
            guard timer == nil else { return }
            last = .now()
            let new = DispatchSource.makeTimerSource(queue: queue)
            new.schedule(deadline: .now(), repeating: 1.0 / 120, leeway: .milliseconds(1))
            new.setEventHandler { [self] in frame() }
            timer = new
            new.resume()
        }
    }

    private func frame() {
        let now = DispatchTime.now()
        let seconds = max(Double(now.uptimeNanoseconds - last.uptimeNanoseconds) / 1e9, 1.0 / 240)
        last = now
        let move = scroll.frame(after: seconds, glide: glide)
        if move.down != 0 || move.across != 0 {
            let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                wheel1: Int32(clamping: move.down), wheel2: Int32(clamping: move.across), wheel3: 0)
            event?.flags = flags
            event?.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            // Posted after the point where Mira listens, so it never sees its own events.
            event?.post(tap: .cgSessionEventTap)
        }
        if !scroll.isMoving {
            timer?.cancel()
            timer = nil
        }
    }
}
