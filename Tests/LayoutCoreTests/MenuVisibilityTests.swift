import XCTest
@testable import LayoutCore

final class MenuVisibilityTests: XCTestCase {
    private func key(_ name: String) -> [String: Any] { ["bundle": ["_0": name]] }
    private func encode(_ values: [Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
    }

    private func edit(_ data: Data, hiding: Set<String>, previous: Set<String> = []) throws -> MenuVisibility {
        try MenuVisibility(data: data, requested: hiding, restoring: previous, ownID: "mira")
    }

    func testOnlyChangesVisibleThirdPartyAppsAndPreservesOtherSettings() throws {
        let records: [Any] = [
            key("first"), ["isAllowed": true, "custom": 35] as [String: Any],
            key("second"), ["isAllowed": false],
            key("mira"), ["isAllowed": true],
            key("com.apple.example"), ["isAllowed": true],
            ["opaque": 78], ["field": "untouched"],
            key("other"), ["isAllowed": true]
        ]
        let change = try edit(encode(records), hiding: ["first", "second", "mira", "com.apple.example", "unknown"])
        XCTAssertEqual(change.grouped, ["first"])
        let hidden = try XCTUnwrap(change.replacement)
        let again = try edit(hidden, hiding: ["first"], previous: change.grouped)
        XCTAssertNil(again.replacement)
        XCTAssertEqual(again.grouped, ["first"])
        let restore = try edit(hidden, hiding: [], previous: change.grouped)
        let result = try PropertyListSerialization.propertyList(from: XCTUnwrap(restore.replacement), format: nil)
        XCTAssertEqual(result as? NSArray, records as NSArray)
        XCTAssertTrue(restore.grouped.isEmpty)
    }

    func testLeavesProtectedLocationsAndUnknownOwnersAlone() throws {
        let settings: [String: Any] = ["isAllowed": true, "menuItemLocations": [key("mira")]]
        let change = try edit(encode([key("shared"), settings, ["future": "key"], ["isAllowed": true]]),
                              hiding: ["shared", "future"])
        XCTAssertNil(change.replacement)
        XCTAssertEqual(change.grouped, [])
    }

    func testRefusesAmbiguousOrMalformedSwitches() throws {
        for records: [Any] in [[key("a")], [key("a"), ["isAllowed": 1]],
                               [key("a"), ["isAllowed": true], key("a"), ["isAllowed": false]]] {
            XCTAssertThrowsError(try edit(encode(records), hiding: ["a"]))
        }
        XCTAssertThrowsError(try edit(Data(), hiding: []))
    }

    func testHiddenProcessStaysAvailableWhileOtherProcessesRefresh() {
        struct Item: Equatable { let pid: Int32, name: String }
        let hidden = Item(pid: 8, name: "Hidden")
        let old = [hidden, Item(pid: 9, name: "One"), Item(pid: 9, name: "Two")]
        let fresh = [Item(pid: 9, name: "Replacement")]
        XCTAssertEqual(MenuVisibility.merge(fresh, cached: old, process: \.pid), fresh + [hidden])
    }

    func testHelperUsesItsHostSwitchAndRestoresTheHost() throws {
        let settings: [String: Any] = ["isAllowed": true, "menuItemLocations": [key("helper")]]
        let source = try encode([key("host"), settings, key("other"), ["isAllowed": true]])
        let change = try MenuVisibility(data: source, requested: ["helper", "nested"], restoring: [],
                                        ownID: "mira", parents: ["nested": "other"])
        XCTAssertEqual(change.grouped, ["host", "other"])
        XCTAssertEqual(change.managedApps, ["helper", "nested"])
        let restore = try edit(XCTUnwrap(change.replacement), hiding: [], previous: change.grouped)
        XCTAssertTrue(restore.grouped.isEmpty)
        XCTAssertNotNil(restore.replacement)
    }

    func testAmbiguousHelperIsSkippedAndDirectMatchWins() throws {
        let settings: [String: Any] = ["isAllowed": true, "menuItemLocations": [key("helper")]]
        let records: [Any] = [key("a"), settings, key("b"), settings]
        XCTAssertNil(try edit(encode(records), hiding: ["helper"]).replacement)
        let direct = try edit(encode(records + [key("helper"), ["isAllowed": true]]), hiding: ["helper"])
        XCTAssertEqual(direct.grouped, ["helper"])
    }

    func testMissingSwitchCanBeRestoredLaterWithoutBlockingOtherIcons() throws {
        let first = try edit(encode([key("a"), ["isAllowed": false]]), hiding: [], previous: ["a", "b"])
        XCTAssertNotNil(first.replacement)
        XCTAssertEqual(first.grouped, ["b"])
        let later = try edit(encode([key("b"), ["isAllowed": false]]), hiding: [], previous: first.grouped)
        XCTAssertNotNil(later.replacement)
        XCTAssertTrue(later.grouped.isEmpty)
    }

    func testFailedVerificationRetainsRecoveryRecord() throws {
        let original = try encode([key("a"), ["isAllowed": true]])
        var recovery = Set<String>()
        XCTAssertThrowsError(try MenuVisibility.apply(requested: ["a"], restoring: [], ownID: "mira",
            read: { original }, write: { _ in }, remember: { recovery = $0 }))
        XCTAssertEqual(recovery, ["a"])
    }

    func testCrashDuringSwitchLeavesEnoughInformationToRestore() throws {
        var data = try encode([key("a"), ["isAllowed": false], key("b"), ["isAllowed": true]])
        var recovery: Set<String> = ["a"]
        XCTAssertThrowsError(try MenuVisibility.apply(requested: ["b"], restoring: recovery, ownID: "mira",
            read: { data }, write: {
                XCTAssertEqual(recovery, ["a", "b"])
                data = $0
                throw CocoaError(.fileWriteUnknown)
            }, remember: { recovery = $0 }))
        XCTAssertEqual(recovery, ["a", "b"])
        try MenuVisibility.apply(requested: [], restoring: recovery, ownID: "mira", read: { data },
                                 write: { data = $0 }, remember: { recovery = $0 })
        XCTAssertTrue(recovery.isEmpty)
        XCTAssertEqual(try edit(data, hiding: ["a", "b"]).grouped, ["a", "b"])
    }

    func testAbortsIfPreferencesChangeOrRecoveryCannotBeSaved() throws {
        let source = try encode([key("a"), ["isAllowed": true]])
        var reads = 0
        XCTAssertThrowsError(try MenuVisibility.apply(requested: ["a"], restoring: [], ownID: "mira", read: {
            reads += 1
            return reads == 1 ? source : Data()
        }, write: { _ in XCTFail() }, remember: { _ in XCTFail() }))
        XCTAssertThrowsError(try MenuVisibility.apply(requested: ["a"], restoring: [], ownID: "mira",
            read: { source }, write: { _ in XCTFail() }, remember: { _ in throw CocoaError(.fileWriteNoPermission) }))
    }
}
