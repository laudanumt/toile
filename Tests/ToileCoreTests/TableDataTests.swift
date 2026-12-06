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
    // MARK: - Heading rows

    /// A table saved before headings existed has no `isHeading` key at all, and
    /// must still decode rather than throwing and losing the handout.
    func testRowDecodesFromJSONWrittenBeforeHeadingsExisted() throws {
        let json = Data("""
        {"id":"B8E8B0E4-0F6E-4E5F-9A3E-0B8E6E4F1A2C","cells":["Chest","38","40"]}
        """.utf8)
        let row = try JSONDecoder().decode(TableData.Row.self, from: json)
        XCTAssertEqual(row.cells, ["Chest", "38", "40"])
        XCTAssertFalse(row.isHeading)
    }

    func testHeadingRowsAreLeftOutOfTotals() {
        var table = TableData(columns: [.init("Piece"), .init("Cut", numeric: true)], emptyRows: 0, showsTotal: true)
        table.rows = [.init(["BODY", "99"], isHeading: true),
                      .init(["Front", "2"]),
                      .init(["Back", "1"])]
        XCTAssertEqual(table.total(ofColumn: 1), 3)
    }

    func testPlainTextPrintsOnlyTheLabelOfAHeading() {
        var table = TableData(columns: [.init("Piece"), .init("Cut")], emptyRows: 0)
        table.rows = [.init(["BODY", "ignored"], isHeading: true), .init(["Front", "2"])]
        let lines = table.plainText.split(separator: "\n").map(String.init)
        XCTAssertTrue(lines.contains("BODY"), lines.description)
        XCTAssertFalse(lines.contains { $0.contains("ignored") }, lines.description)
        XCTAssertTrue(lines.contains("Front\t2"), lines.description)
    }

    func testHeadingFlagSurvivesCopyPaste() throws {
        let block = Block(kind: .table, order: 0)
        var table = TableData(columns: [.init("Piece"), .init("Cut")], emptyRows: 0)
        table.rows = [.init(["BODY"], isHeading: true), .init(["Front", "2"])]
        block.table = table
        let pasted = try XCTUnwrap(BlockClip.decode(BlockClip(blocks: [block]).encoded()!)).makeBlocks()[0]
        XCTAssertEqual(pasted.table?.rows.map(\.isHeading), [true, false])
    }
}
