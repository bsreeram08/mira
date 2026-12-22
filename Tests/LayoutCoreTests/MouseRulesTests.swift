import CoreGraphics
import XCTest
@testable import LayoutCore

final class MouseRulesTests: XCTestCase {
    func testSideButtonsOnly() {
        let settings = MouseSettings()
        XCTAssertEqual((0...6).map { settings.action(for: $0) }, [.none, .none, .none, .back, .forward, .none, .none])
    }

    func testReversesTheWheelButNotTheTrackpad() {
        for (units, sign) in [(CGScrollEventUnit.line, Int64(-1)), (.pixel, 1)] {
            let event = CGEvent(scrollWheelEvent2Source: nil, units: units, wheelCount: 2, wheel1: 30, wheel2: -20, wheel3: 0)!
            let fields: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2,
                                          .scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2]
            let before = fields.map(event.getIntegerValueField)
            XCTAssertNotEqual(before, [0, 0, 0, 0])
            reverseWheel(event)
            XCTAssertEqual(fields.map(event.getIntegerValueField), before.map { $0 * sign })
        }
    }
}
