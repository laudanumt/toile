import XCTest
@testable import ToileCore

final class TableDataTests: XCTestCase {

    func testTotalsReadTheNumberAtTheStartOfEachCell() {
        var table = TableData(columns: [.init("Piece"), .init("Cut", numeric: true), .init("Yield", numeric: true)],
                              emptyRows: 0, showsTotal: true)
        table.rows = [
            .init(["Front", "2", "1½ yd"]),
            .init(["Back", "1 on fold", "1 1/4 yd"]),
            .init(["Sleeve", "2", ""]),
            .init(["Facing", "", "0.5"])
        ]
        XCTAssertEqual(table.total(ofColumn: 1), 5)
        XCTAssertEqual(table.totalText(ofColumn: 1), "5")
        XCTAssertEqual(table.total(ofColumn: 2), 3.25)
        XCTAssertEqual(table.totalText(ofColumn: 2), "3¼ yd")
        XCTAssertNil(table.total(ofColumn: 0), "a text column has no total")
    }

    func testLeadingNumbers() {
        XCTAssertEqual(TableData.leadingNumber("¾"), 0.75)
        XCTAssertEqual(TableData.leadingNumber("1/2"), 0.5)
        XCTAssertEqual(TableData.leadingNumber("2.25 m"), 2.25)
        XCTAssertNil(TableData.leadingNumber("mirrored"))
        XCTAssertNil(TableData.leadingNumber(""))
    }

    func testRowsAndColumnsStayInStep() {
        var table = TableData(columns: [.init("A"), .init("B")], emptyRows: 2)
        table.addColumn("C")
        XCTAssertTrue(table.rows.allSatisfy { $0.cells.count == 3 })
        table.removeColumn(table.columns[1].id)
        XCTAssertEqual(table.columns.map(\.title), ["A", "C"])
        XCTAssertTrue(table.rows.allSatisfy { $0.cells.count == 2 })
        let first = table.rows[0].id
        table.addRow(after: first)
        XCTAssertEqual(table.rows.count, 3)
        table.removeRow(first)
        XCTAssertEqual(table.rows.count, 2)
    }

    func testPatternCardTemplate() throws {
        let blocks = PageTemplates.patternCard.makeBlocks()
        XCTAssertEqual(blocks.map(\.kind), [.patternCard])
        let card = try XCTUnwrap(blocks[0].card)
        XCTAssertEqual(card.leftFields.map(\.label), ["Style number", "Style name", "Description"])
        XCTAssertEqual(card.rightFields.map(\.label), ["Size range", "Season", "Patternmaker"])
        XCTAssertEqual(card.pieces.columns.map(\.title), ["Piece", "Cut", "Yield"])
        XCTAssertTrue(card.pieces.showsTotal)
        XCTAssertEqual(card.notes.map(\.label), ["Trims", "Seam allowance", "Directions", "Other"])
    }

    func testPatternCardSurvivesCopyPasteAndTemplates() throws {
        let block = PageTemplates.patternCard.makeBlocks()[0]
        var card = try XCTUnwrap(block.card)
        card.leftFields[0].value = "TT-024"
        card.sketches = [UUID()]
        block.card = card
        let pasted = try XCTUnwrap(BlockClip.decode(BlockClip(blocks: [block]).encoded()!)).makeBlocks()[0]
        XCTAssertEqual(pasted.card, card)
        XCTAssertEqual(BlockTemplate(name: "Card", from: block).makeBlock(order: 0).card, card)
        XCTAssertTrue(card.plainText.contains("Style number: TT-024"))
    }

    func testTablesSurviveCopyPasteAndTemplates() throws {
        let block = Block(kind: .table, order: 0)
        block.caption = "Pieces"
        block.table = TableData(columns: [.init("Piece"), .init("Cut", numeric: true)], emptyRows: 2, showsTotal: true)
        let pasted = try XCTUnwrap(BlockClip.decode(BlockClip(blocks: [block]).encoded()!)).makeBlocks()[0]
        XCTAssertEqual(pasted.table, block.table)
        XCTAssertEqual(BlockTemplate(name: "Pieces", from: block).makeBlock(order: 0).table, block.table)
    }
}
