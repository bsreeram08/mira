import CoreGraphics
import XCTest
@testable import LayoutCore

final class WindowMoveTests: XCTestCase {
    // A laptop with a bigger display on its left, bottom edges lined up.
    let laptop = Area(frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                      usable: CGRect(x: 0, y: 38, width: 1512, height: 944))
    let monitor = Area(frame: CGRect(x: -2560, y: -458, width: 2560, height: 1440),
                       usable: CGRect(x: -2560, y: -428, width: 2560, height: 1410))
    let loose = CGRect(x: 200, y: 200, width: 600, height: 400)

    func go(_ window: CGRect, _ moves: WindowMove...) -> CGRect {
        moves.reduce(window) { destination(of: $0, $1, areas: [laptop, monitor])! }
    }

    func testSnapsToEachHalf() {
        XCTAssertEqual(go(loose, .left), CGRect(x: 0, y: 38, width: 756, height: 944))
        XCTAssertEqual(go(loose, .right), CGRect(x: 756, y: 38, width: 756, height: 944))
        XCTAssertEqual(go(loose, .up), CGRect(x: 0, y: 38, width: 1512, height: 472))
        XCTAssertEqual(go(loose, .down), CGRect(x: 0, y: 510, width: 1512, height: 472))
        XCTAssertEqual(go(loose, .fill), laptop.usable)
    }

    func testRepeatedArrowsCrossDisplaysAndComeBack() {
        let monitorRight = CGRect(x: -1280, y: -428, width: 1280, height: 1410)
        XCTAssertEqual(go(loose, .left, .left), monitorRight)
        XCTAssertEqual(go(loose, .left, .left, .left), CGRect(x: -2560, y: -428, width: 1280, height: 1410))
        XCTAssertEqual(go(loose, .left, .left, .right), go(loose, .left))
    }

    func testStopsAtTheOuterEdge() {
        XCTAssertEqual(go(loose, .right, .right), go(loose, .right))
        XCTAssertEqual(go(loose, .up, .up), go(loose, .up))
    }

    func testLeftSideStaysOnItsDisplay() {
        XCTAssertEqual(go(loose, .leftSide, .leftSide), go(loose, .left))
    }

    func testUpReachesADisplayAbove() {
        let above = Area(frame: CGRect(x: -524, y: -1440, width: 2560, height: 1440),
                         usable: CGRect(x: -524, y: -1410, width: 2560, height: 1410))
        let top = destination(of: loose, .up, areas: [laptop, above])!
        XCTAssertEqual(destination(of: top, .up, areas: [laptop, above]),
                       CGRect(x: -524, y: -705, width: 2560, height: 705))
    }

    func testOffScreenWindowUsesTheClosestDisplay() {
        XCTAssertEqual(go(CGRect(x: 5000, y: 100, width: 300, height: 300), .fill), laptop.usable)
        XCTAssertNil(destination(of: loose, .fill, areas: []))
    }
}
