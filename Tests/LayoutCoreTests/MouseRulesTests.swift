import CoreGraphics
import XCTest
@testable import LayoutCore

final class MouseRulesTests: XCTestCase {
    func testSideButtonsOnly() {
        let settings = MouseSettings()
        XCTAssertEqual((0...6).map { settings.action(forButton: $0) },
                       [.none, .none, .none, .back, .forward, .none, .none])
    }

    let fields: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2,
                                  .scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2]

    func scroll(_ down: Int32, _ across: Int32, units: CGScrollEventUnit = .line) -> CGEvent {
        CGEvent(scrollWheelEvent2Source: nil, units: units, wheelCount: 2, wheel1: down, wheel2: across, wheel3: 0)!
    }

    func testReversesTheWheelButNotTheTrackpad() {
        var settings = MouseSettings()
        settings.reverseWheel = true
        for (units, sign) in [(CGScrollEventUnit.line, Int64(-1)), (.pixel, 1)] {
            let event = scroll(30, -20, units: units)
            let before = fields.map(event.getIntegerValueField)
            XCTAssertNotEqual(before[0], 0)
            XCTAssertNil(adjustWheel(event, settings))
            XCTAssertEqual(fields.map(event.getIntegerValueField), [before[0] * sign, before[1], before[2] * sign, before[3]])
        }
    }

    func testThumbWheel() {
        var settings = MouseSettings()
        XCTAssertNil(adjustWheel(scroll(0, 2), settings), "scrolls normally")
        settings.thumbWheel = .volume
        XCTAssertEqual(adjustWheel(scroll(0, 2), settings), 2)
        XCTAssertNil(adjustWheel(scroll(3, 0), settings), "the main wheel still scrolls")
        XCTAssertNil(adjustWheel(scroll(0, 2, units: .pixel), settings), "so does the trackpad")
        let shifted = scroll(0, 2)
        shifted.flags = .maskShift
        XCTAssertNil(adjustWheel(shifted, settings))
        settings.reverseThumbWheel = true
        XCTAssertEqual(adjustWheel(scroll(0, 2), settings), -2)
    }

    func testGestures() {
        var tracker = GestureTracker()
        XCTAssertNil(tracker.button(down: true))
        XCTAssertNil(tracker.move(dx: 5, dy: -5, distance: 100))
        XCTAssertEqual(tracker.button(down: false), .gesturePress)

        XCTAssertNil(tracker.button(down: true))
        XCTAssertNil(tracker.move(dx: -60, dy: 10, distance: 100))
        XCTAssertEqual(tracker.move(dx: -60, dy: 10, distance: 100), .gestureLeft)
        XCTAssertNil(tracker.move(dx: -500, dy: 0, distance: 100), "only once per hold")
        XCTAssertNil(tracker.button(down: false), "a gesture isn't also a press")
        XCTAssertNil(tracker.move(dx: 500, dy: 0, distance: 100), "not held")

        _ = tracker.button(down: true)
        XCTAssertEqual(tracker.move(dx: 0, dy: -100, distance: 100), .gestureUp)
    }

    func testSteps() {
        var counter = StepCounter()
        XCTAssertEqual([4, 4, 4, -1, -9].map { counter.add($0, size: 10) }, [0, 0, 1, 0, -1])
    }

    func testPointerSpeeds() {
        // 200 to 4000 in steps of 50.
        let result = pointerSpeeds([0x00, 0xC8, 0xE0, 0x32, 0x0F, 0xA0, 0, 0])
        XCTAssertEqual(result?.range, 200...4000)
        XCTAssertEqual(result?.step, 50)
        XCTAssertNil(pointerSpeeds([0, 0]))
    }

    func testSettingsSurviveSaving() throws {
        var settings = MouseSettings()
        settings[.gestureUp] = .copy
        settings.pointerSpeed = 1200
        XCTAssertEqual(try JSONDecoder().decode(MouseSettings.self, from: JSONEncoder().encode(settings)), settings)
    }
}
