import XCTest
@testable import ToileCore

final class TagsTests: XCTestCase {

    func testOneSpellingPerTag() {
        XCTAssertEqual(Tags.normalize("Draping"), "draping")
        XCTAssertEqual(Tags.normalize("#draping "), "draping")
        XCTAssertEqual(Tags.normalize("##Week 6"), "week-6")
        XCTAssertNil(Tags.normalize("  # "))
    }

    func testAddingNeverDoublesUp() {
        let tags = Tags.adding("draping, Sleeves,#draping", to: ["sleeves"])
        XCTAssertEqual(tags, ["sleeves", "draping"])
    }

    func testHashSearchMeansExactlyThatTag() {
        XCTAssertEqual(Tags.tagQuery("#Draping"), "draping")
        XCTAssertNil(Tags.tagQuery("draping"))
    }

    func testMostUsedComeFirst() {
        XCTAssertEqual(Tags.inUse([["a", "b"], ["b"], ["c", "b", "a"]]), ["b", "a", "c"])
    }

    func testCourseBecomesATagAndIsSearchable() {
        let handout = Handout(title: "Zipper", courseName: "Zippers")
        handout.adoptCourseAsTag()
        XCTAssertNil(handout.courseName)
        XCTAssertEqual(handout.tags, ["zippers"])
        XCTAssertTrue(handout.searchIndex.contains("zippers"))
    }

    func testRemovingATag() {
        let handout = Handout(title: "Sleeve")
        handout.addTags("sleeves, week 6")
        handout.removeTag("sleeves")
        XCTAssertEqual(handout.tags, ["week-6"])
    }
}
