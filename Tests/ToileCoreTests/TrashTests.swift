import XCTest
@testable import ToileCore

/// The Trash is one rule applied three times: deleting stamps a date, putting back
/// clears it, and every list hides anything with a date on it.
final class TrashTests: XCTestCase {

    func testNewThingsAreNotInTheTrash() {
        XCTAssertNil(Handout(title: "Dart manipulation").deletedAt)
        XCTAssertNil(ReferenceItem(title: "Balenciaga shoulder").deletedAt)
        XCTAssertNil(ReadLaterItem(title: "Pattern cutting lecture").deletedAt)
    }

    func testDeletingAHandoutOnlyStampsADate() {
        let handout = Handout(title: "Sleeve draft")
        handout.moveToTrash()
        XCTAssertTrue(handout.isTrashed)
        XCTAssertNotNil(handout.deletedAt, "deleting must be reversible, so the record stays")
        // The handout itself is untouched: the Trash is not an edit.
        XCTAssertEqual(handout.title, "Sleeve draft")
    }

    func testPuttingBackClearsTheDate() {
        let handout = Handout(title: "Sleeve draft")
        handout.moveToTrash()
        handout.putBack()
        XCTAssertNil(handout.deletedAt)
        XCTAssertFalse(handout.isTrashed)
    }

    /// References and saved links behave the same way, or the Trash would only be
    /// trustworthy for one of the three sections.
    func testReferencesAndSavedLinksTrashTheSameWay() {
        let reference = ReferenceItem(title: "Collar study")
        let saved = ReadLaterItem(title: "Toile fitting video", kind: .video)

        reference.moveToTrash()
        saved.moveToTrash()
        XCTAssertTrue(reference.isTrashed)
        XCTAssertTrue(saved.isTrashed)

        reference.putBack()
        saved.putBack()
        XCTAssertFalse(reference.isTrashed)
        XCTAssertFalse(saved.isTrashed)
    }

    /// Reading a handout rebuilds its search text; that must not revive something
    /// sitting in the Trash.
    func testReindexingDoesNotPutAHandoutBack() {
        let handout = Handout(title: "Trouser block")
        handout.moveToTrash()
        let deletedAt = handout.deletedAt
        handout.reindex()
        XCTAssertEqual(handout.deletedAt, deletedAt)
    }
}
