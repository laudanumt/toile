import XCTest
@testable import ToileCore

final class BlockTemplateTests: XCTestCase {

    private func sheetBlock() -> Block {
        let block = Block(kind: .measurements, order: 0)
        var sheet = MeasurementTemplates.sleeveDraft.sheet
        sheet.rows[0].inputValue = 254
        block.sheet = sheet
        block.sharedName = "Client"
        return block
    }

    func testSavingCopiesTheBlock() {
        let block = Block(kind: .text, order: 3)
        block.text = "Mark the notches before cutting."
        let template = BlockTemplate(name: "Notches", from: block)
        XCTAssertEqual(template.kind, .text)
        XCTAssertEqual(template.text, "Mark the notches before cutting.")
    }

    func testUsingMakesAnIndependentBlock() {
        let block = Block(kind: .heading, order: 0)
        block.text = "Sleeve"
        let template = BlockTemplate(name: "Sleeve", from: block)
        let copy = template.makeBlock(order: 5)
        XCTAssertNotEqual(copy.id, block.id)
        XCTAssertEqual(copy.order, 5)
        copy.text = "Changed"
        XCTAssertEqual(template.text, "Sleeve", "editing the copy must not change the template")
    }

    func testNumbersCanBeLeftBehind() {
        let template = BlockTemplate(name: "Sleeve draft", from: sheetBlock(), clearingNumbers: true)
        let sheet = try! XCTUnwrap(template.sheet)
        XCTAssertTrue(sheet.rows.allSatisfy { $0.inputValue == nil })
        XCTAssertEqual(sheet.rows.count, MeasurementTemplates.sleeveDraft.sheet.rows.count,
                       "the rows and formulas stay")
    }

    func testNumbersKeptWhenAsked() {
        let template = BlockTemplate(name: "Sleeve draft", from: sheetBlock(), clearingNumbers: false)
        XCTAssertEqual(template.sheet?.rows[0].inputValue, 254)
    }

    func testSharedNameIsNeverCopied() {
        let template = BlockTemplate(name: "Client", from: sheetBlock())
        XCTAssertNil(template.makeBlock(order: 0).sharedName)
    }

    func testSuggestedNames() {
        let heading = Block(kind: .heading, order: 0)
        heading.text = "Two part sleeve"
        XCTAssertEqual(BlockTemplate.suggestedName(for: heading), "Two part sleeve")
        XCTAssertEqual(BlockTemplate.suggestedName(for: Block(kind: .measurements, order: 0)), "Measurements")
    }
}
