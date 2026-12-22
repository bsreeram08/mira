import XCTest
@testable import LayoutCore

final class SmoothScrollTests: XCTestCase {
    func run(_ scroll: inout SmoothScroll) -> [Int] {
        var frames: [Int] = []
        while scroll.isMoving, frames.count < 1000 { frames.append(scroll.frame(after: 1 / 120, glide: 0.1).down) }
        return frames
    }

    func testCoversTheWholeDistanceAndStops() {
        for distance in [1.0, 7, 40, -40, 333] {
            var scroll = SmoothScroll()
            scroll.add(down: distance, across: 0)
            let frames = run(&scroll)
            XCTAssertEqual(frames.reduce(0, +), Int(distance))
            XCTAssertLessThan(frames.count, 120, "stops within a second")
            XCTAssertFalse(scroll.isMoving)
        }
    }

    func testEasesOut() {
        var scroll = SmoothScroll()
        scroll.add(down: 400, across: 0)
        let frames = run(&scroll)
        XCTAssertGreaterThan(frames[0], frames[20])
    }

    func testTurningBackIsImmediate() {
        var scroll = SmoothScroll()
        scroll.add(down: 400, across: 0)
        _ = scroll.frame(after: 1 / 120, glide: 0.1)
        scroll.add(down: -40, across: 0)
        XCTAssertEqual(run(&scroll).reduce(0, +), -40)
    }

    func testOldSavedSettingsStillLoad() throws {
        // Saved before smooth scrolling existed. Choices already made must not be lost.
        let old = #"{"actions":["back","copy"],"reverseWheel":true,"thumbWheel":"volume","reverseThumbWheel":false}"#
        let settings = try JSONDecoder().decode(MouseSettings.self, from: Data(old.utf8))
        XCTAssertEqual(settings[.back], .copy)
        XCTAssertTrue(settings.reverseWheel)
        XCTAssertEqual(settings.thumbWheel, .volume)
        XCTAssertFalse(settings.smoothScroll)
    }
}
