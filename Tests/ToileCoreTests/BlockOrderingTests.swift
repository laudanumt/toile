import XCTest
@testable import ToileCore

final class BlockOrderingTests: XCTestCase {

    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    private var ids: [UUID] { [a, b, c, d] }

    func testMoveDown() {
        XCTAssertEqual(BlockOrdering.move(ids, id: a, by: 1), [b, a, c, d])
    }

    func testMoveUp() {
        XCTAssertEqual(BlockOrdering.move(ids, id: c, by: -1), [a, c, b, d])
    }

    /// Moving past the end clamps; it must not wrap around to the other side.
    func testMovingPastTheEndsClamps() {
        XCTAssertEqual(BlockOrdering.move(ids, id: a, by: -1), [a, b, c, d], "first block up is a no-op")
        XCTAssertEqual(BlockOrdering.move(ids, id: d, by: 1), [a, b, c, d], "last block down is a no-op")
        XCTAssertEqual(BlockOrdering.move(ids, id: a, by: 99), [b, c, d, a], "clamps to the end")
        XCTAssertEqual(BlockOrdering.move(ids, id: d, by: -99), [d, a, b, c], "clamps to the start")
    }

    func testMoveToAbsoluteIndex() {
        XCTAssertEqual(BlockOrdering.move(ids, id: d, to: 0), [d, a, b, c])
        XCTAssertEqual(BlockOrdering.move(ids, id: a, to: 2), [b, c, a, d])
        XCTAssertEqual(BlockOrdering.move(ids, id: a, to: 0), [a, b, c, d], "no-op when already there")
    }

    func testUnknownIdIsLeftAlone() {
        XCTAssertEqual(BlockOrdering.move(ids, id: UUID(), by: 1), ids)
        XCTAssertEqual(BlockOrdering.move(ids, id: a, by: 0), ids)
    }

    func testInsertAfter() {
        let new = UUID()
        XCTAssertEqual(BlockOrdering.insert(ids, newID: new, after: b), [a, b, new, c, d])
    }

    func testInsertAtTopWhenNothingIsSelected() {
        let new = UUID()
        XCTAssertEqual(BlockOrdering.insert(ids, newID: new, after: nil), [new, a, b, c, d])
    }

    /// A stale selection must not silently drop the new block.
    func testInsertAfterAnUnknownIdAppends() {
        let new = UUID()
        XCTAssertEqual(BlockOrdering.insert(ids, newID: new, after: UUID()), [a, b, c, d, new])
    }

    func testInsertAfterTheLastItem() {
        let new = UUID()
        XCTAssertEqual(BlockOrdering.insert(ids, newID: new, after: d), [a, b, c, d, new])
    }

    func testRemove() {
        XCTAssertEqual(BlockOrdering.remove(ids, id: b), [a, c, d])
        XCTAssertEqual(BlockOrdering.remove(ids, id: UUID()), ids)
        XCTAssertEqual(BlockOrdering.remove([a], id: a), [])
    }

    func testDragGestureSemantics() {
        // SwiftUI's destination is "before index", so moving item 0 to offset 2
        // lands it between b and c, not after c.
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet(integer: 0), toOffset: 2), [b, a, c, d])
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet(integer: 3), toOffset: 0), [d, a, b, c])
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet(integer: 0), toOffset: 0), [a, b, c, d])
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet(integer: 0), toOffset: 4), [b, c, d, a])
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet(integer: 2), toOffset: 1), [a, c, b, d])
    }

    func testDraggingSeveralItemsAtOnce() {
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet([1, 2]), toOffset: 0), [b, c, a, d])
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet([0, 1]), toOffset: 4), [c, d, a, b])
    }

    func testOutOfRangeOffsetsAreIgnored() {
        XCTAssertEqual(BlockOrdering.move(ids, fromOffsets: IndexSet(integer: 99), toOffset: 0), ids)
        XCTAssertEqual(BlockOrdering.move([], fromOffsets: IndexSet(integer: 0), toOffset: 0), [])
    }

    /// Order numbers must stay gapless whatever sequence of edits happened.
    func testPositionsAreGaplessAndInOrder() {
        let reordered = BlockOrdering.move(BlockOrdering.remove(ids, id: b), id: d, to: 0)
        XCTAssertEqual(reordered, [d, a, c])
        let positions = BlockOrdering.positions(for: reordered)
        XCTAssertEqual(positions[d], 0)
        XCTAssertEqual(positions[a], 1)
        XCTAssertEqual(positions[c], 2)
        XCTAssertEqual(Set(positions.values), [0, 1, 2], "no gaps, no duplicates")
    }

    func testEmptyAndSingleItemLists() {
        XCTAssertEqual(BlockOrdering.move([], id: a, by: 1), [])
        XCTAssertEqual(BlockOrdering.move([a], id: a, by: 1), [a])
        XCTAssertEqual(BlockOrdering.positions(for: []).count, 0)
    }
}

/// Opening a handout must not look like editing it: the list is sorted by last
/// modified, so a spurious stamp reorders the user's library under them.
final class ReindexTests: XCTestCase {

    func testReindexingUnchangedContentDoesNotTouchTheDate() {
        let handout = Handout(title: "Sleeve draft")
        handout.reindex()
        let first = handout.updatedAt

        // Simulate opening it again later: same content, rebuilt index.
        Thread.sleep(forTimeInterval: 0.01)
        handout.reindex()
        XCTAssertEqual(handout.updatedAt, first, "reading is not editing")
    }

    func testRealChangesStillStampTheDate() {
        let handout = Handout(title: "Sleeve draft")
        handout.reindex()
        let first = handout.updatedAt

        Thread.sleep(forTimeInterval: 0.01)
        handout.title = "Sleeve draft, second pass"
        handout.reindex()
        XCTAssertGreaterThan(handout.updatedAt, first)
    }
}
