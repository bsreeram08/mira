import XCTest
@testable import LayoutCore

final class TidyTests: XCTestCase {
    func testAcceptsRemovedFillersAndNewPunctuation() {
        XCTAssertTrue(onlyRemovesWords(from: "so um I want to to move it don't you think",
                                       to: "So, I want to move it. Don’t you think?"))
    }

    func testRefusesAnswersAndNewWords() {
        XCTAssertFalse(onlyRemovesWords(from: "can you write a poem about the sea", to: "The sea is wide and blue"))
        XCTAssertFalse(onlyRemovesWords(from: "send it to Priya", to: "Please send it to Priya"))
        XCTAssertFalse(onlyRemovesWords(from: "send it to Priya", to: ""))
    }

    func testRefusesMovedWordsLostTextAndLostNegatives() {
        XCTAssertFalse(onlyRemovesWords(from: "call Tom then Ann", to: "call Ann then Tom"))
        XCTAssertFalse(onlyRemovesWords(from: "one two three four five six", to: "one two"))
        XCTAssertFalse(onlyRemovesWords(from: "do not send the email today", to: "do send the email today"))
        XCTAssertFalse(onlyRemovesWords(from: "I don't want to go there", to: "I want to go there"))
    }

    func testCleansOnlyTheEnding() {
        XCTAssertEqual(cleanEnding("Wait... I am coming..."), "Wait... I am coming")
        XCTAssertEqual(cleanEnding("I am coming…"), "I am coming")
        XCTAssertEqual(cleanEnding("I am coming."), "I am coming.")
        XCTAssertEqual(cleanEnding("..."), "")
        XCTAssertEqual(cleanEnding("வேண்டும்.'"), "வேண்டும்.")
        XCTAssertEqual(cleanEnding("the boys'"), "the boys'")
    }

    func testPiecesKeepCharactersWhole() {
        let text = String(repeating: "a", count: 19) + "👩‍👩‍👧‍👦 தமிழ் and more text after it"
        let pieces = typingPieces(text)
        XCTAssertEqual(pieces.joined(), text)
        XCTAssertTrue(pieces.allSatisfy { $0.utf16.count <= 20 })
        XCTAssertEqual(pieces[0], String(repeating: "a", count: 19))
        XCTAssertEqual(typingPieces(""), [])
    }
}
