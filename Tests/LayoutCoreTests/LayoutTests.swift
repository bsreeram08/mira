import XCTest
@testable import LayoutCore

final class LayoutTests: XCTestCase {
    let builtin = Screen(identity: ScreenIdentity(vendor: 1, model: 1, serial: 1), builtin: true, x: 0, y: 0,
                         mode: Mode(width: 1512, height: 982, pixelWidth: 3024, pixelHeight: 1964, refreshRate: 120))
    let external = Screen(identity: ScreenIdentity(vendor: 2, model: 2, serial: 2), builtin: false, x: -2560, y: -458,
                          mode: Mode(width: 2560, height: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 100))

    func origin(_ screens: [Screen], builtin: Bool) -> [Int] {
        let s = screens.first { $0.builtin == builtin }!
        return [s.x, s.y]
    }

    func testPlaceEachSide() throws {
        let expected: [Side: [Int]] = [.left: [-2560, -458], .right: [1512, -458],
                                       .above: [-524, -1440], .below: [-524, 982]]
        for side in Side.allCases {
            let result = try place([builtin, external], side)
            XCTAssertEqual(origin(result, builtin: true), [0, 0])
            XCTAssertEqual(origin(result, builtin: false), expected[side], "\(side)")
        }
    }

    func testPlaceKeepsExternalAsMain() throws {
        let start = try makeMain([builtin, external], .external)
        XCTAssertEqual(origin(start, builtin: true), [2560, 458])
        let result = try place(start, .right)
        XCTAssertEqual(origin(result, builtin: false), [0, 0])
        XCTAssertEqual(origin(result, builtin: true), [-1512, 458])
    }

    func testPlaceNeedsTwoUprightScreens() {
        var turned = external
        turned.rotation = 90
        XCTAssertThrowsError(try place([builtin], .left))
        XCTAssertThrowsError(try place([builtin, external, external], .left))
        XCTAssertThrowsError(try place([builtin, turned], .left))
    }

    func testCheck() throws {
        try check([external, builtin], against: [builtin, external])
        XCTAssertThrowsError(try check([builtin, external], against: [builtin]))
        XCTAssertThrowsError(try check([builtin], against: [builtin, external]))
        XCTAssertThrowsError(try check([external, external], against: [external, external]))
        var turned = external
        turned.rotation = 90
        XCTAssertThrowsError(try check([builtin, external], against: [builtin, turned]))
    }

    func testSlug() throws {
        XCTAssertEqual(try slug("  LG  Left "), "lg-left")
        for bad in ["", "../x", "a/b", "$(id)", "a\"b", "a\nb", "-rf"] {
            XCTAssertThrowsError(try slug(bad), bad)
        }
    }
}
