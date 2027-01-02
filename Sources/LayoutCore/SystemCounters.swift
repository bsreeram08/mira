import Foundation

/// Compare successive samples. Missing counters, replaced interfaces and a zero interval
/// should never turn into a large spike or a false reading of zero.
public struct SystemCounters {
    public let busy, idle: UInt64
    public let traffic: [String: (received: UInt64, sent: UInt64)]
    public let uptime: TimeInterval

    public init(busy: UInt64, idle: UInt64, traffic: [String: (UInt64, UInt64)], uptime: TimeInterval) {
        self.busy = busy
        self.idle = idle
        self.traffic = traffic
        self.uptime = uptime
    }

    public func cpu(since last: Self) -> Double? {
        guard busy >= last.busy, idle >= last.idle else { return nil }
        let active = Double(busy - last.busy), total = active + Double(idle - last.idle)
        return total > 0 ? active / total : nil
    }

    public func rates(since last: Self) -> (down: Double, up: Double)? {
        let seconds = uptime - last.uptime
        guard seconds > 0 else { return nil }
        var down = 0.0, up = 0.0, matched = false
        for (name, now) in traffic {
            guard let old = last.traffic[name], now.received >= old.received, now.sent >= old.sent else { continue }
            matched = true
            down += Double(now.received - old.received)
            up += Double(now.sent - old.sent)
        }
        return matched ? (down / seconds, up / seconds) : nil
    }
}
