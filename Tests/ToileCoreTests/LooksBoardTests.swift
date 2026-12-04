import XCTest
@testable import ToileCore

final class LooksBoardTests: XCTestCase {

    func testEmptyLooksAreNumbered() {
        let board = LooksBoard(emptyLooks: 3)
        XCTAssertEqual(board.looks.map(\.name), ["Look 1", "Look 2", "Look 3"])
        XCTAssertTrue(board.looks.allSatisfy { $0.stage == .idea && $0.pictureAssetID == nil })
    }

    func testAddLookTakesTheNextNumber() {
        var board = LooksBoard(emptyLooks: 2)
        board.delete(board.looks[0].id)
        board.addLook()
        XCTAssertEqual(board.looks.map(\.name), ["Look 2", "Look 3"])
    }

    func testEncodeDecodeKeepsEverything() {
        var board = LooksBoard(emptyLooks: 2)
        board.looks[0].stage = .toile
        board.looks[0].notes = "Shorten hem"
        board.looks[1].pictureAssetID = UUID()
        let decoded = board.encoded().flatMap(LooksBoard.decode)
        XCTAssertEqual(decoded, board)
    }

    func testSummaryCountsStagesInOrder() {
        var board = LooksBoard(emptyLooks: 4)
        board.looks[0].stage = .final
        board.looks[1].stage = .sketch
        board.looks[2].stage = .sketch
        board.looks[3].stage = .toile
        XCTAssertEqual(board.summary, "2 sketch \u{00B7} 1 toile \u{00B7} 1 final")
        XCTAssertEqual(LooksBoard().summary, "No looks yet")
    }

    func testMoveAndDuplicate() {
        var board = LooksBoard(emptyLooks: 3)
        let second = board.looks[1].id
        board.move(second, by: -1)
        XCTAssertEqual(board.looks.first?.id, second)
        board.move(second, by: -1)  // already first: nothing happens
        XCTAssertEqual(board.looks.first?.id, second)
        board.duplicate(second)
        XCTAssertEqual(board.looks.count, 4)
        XCTAssertEqual(board.looks[1].name, "Look 2 copy")
        XCTAssertNotEqual(board.looks[1].id, second)
    }

    func testCollectionPlanPage() {
        let blocks = PageTemplates.collection.makeBlocks()
        XCTAssertEqual(blocks.map(\.kind), [.text, .heading, .image, .image, .looks, .table, .table])
        XCTAssertEqual(blocks[4].looks?.looks.count, 6)
        XCTAssertEqual(blocks[5].caption, "Fabrics")
        XCTAssertEqual(blocks[5].table?.columns.map(\.title), ["Fabric", "Content", "Supplier", "Price"])
        XCTAssertEqual(blocks[6].caption, "Timeline")
        XCTAssertEqual(blocks[6].table?.rows.map { $0.cells[0] },
                       ["Research", "Sketches", "Patterns", "Toiles", "Samples", "Photoshoot"])
        XCTAssertEqual(PageTemplates.collection.newTitle(), "Collection")
    }

    func testCopiedLooksBlockKeepsItsBoard() {
        let block = Block(kind: .looks, order: 0)
        block.looks = LooksBoard(emptyLooks: 2)
        let pasted = BlockClip(blocks: [block]).makeBlocks().first
        XCTAssertEqual(pasted?.looks, block.looks)
        XCTAssertTrue(BlockClip(blocks: [block]).plainText.contains("Look 1 \u{2013} Idea"))
    }
}
