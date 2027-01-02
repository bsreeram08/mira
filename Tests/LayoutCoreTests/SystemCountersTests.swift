import XCTest
@testable import LayoutCore

final class SystemCountersTests: XCTestCase {
    private let baseline = SystemCounters(busy: 100, idle: 10, traffic: ["en0": (100, 90), "en1": (0, 10)], uptime: 10)

    func testRatesUseElapsedTimeAndCpuUsesTickDeltas() {
        let sample = SystemCounters(busy: 110, idle: 40, traffic: ["en0": (104, 92), "en1": (2, 12)], uptime: 12)
        XCTAssertEqual(sample.cpu(since: baseline), 0.25)
        XCTAssertEqual(sample.rates(since: baseline)?.down, 3)
        XCTAssertEqual(sample.rates(since: baseline)?.up, 2)
    }

    func testResetsAndInterfaceChangesDoNotProduceSpikes() {
        let sample = SystemCounters(busy: 5, idle: 5, traffic: ["en0": (90, 50), "en2": (99, 99)], uptime: 15)
        XCTAssertNil(sample.cpu(since: baseline))
        XCTAssertNil(sample.rates(since: baseline))
        XCTAssertNil(baseline.cpu(since: baseline))
        XCTAssertNil(baseline.rates(since: baseline))
    }
}
