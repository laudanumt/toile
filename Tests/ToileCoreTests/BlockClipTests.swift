import XCTest
@testable import ToileCore

final class BlockClipTests: XCTestCase {

    func testRoundTripMakesIndependentCopies() throws {
        let sheetBlock = Block(kind: .measurements, order: 0)
        sheetBlock.sheet = MeasurementSheet(rows: [
            SheetRow(key: "back_armhole", label: "Back armhole", inputValue: 10 * 25.4)
        ])
        sheetBlock.caption = "Drew"
        sheetBlock.sharedName = "Drew's measurements"
        let textBlock = Block(kind: .text, order: 1)
        textBlock.richText = AttributedString("Take half of back armhole =")

        let data = try XCTUnwrap(BlockClip(blocks: [sheetBlock, textBlock]).encoded())
        let pasted = try XCTUnwrap(BlockClip.decode(data)).makeBlocks(startingAt: 5)

        XCTAssertEqual(pasted.map(\.kind), [.measurements, .text])
        XCTAssertEqual(pasted.map(\.order), [5, 6])
        XCTAssertNotEqual(pasted[0].id, sheetBlock.id, "a paste is a new block")
        XCTAssertEqual(pasted[0].caption, "Drew")
        XCTAssertEqual(pasted[0].sheet?.rows.first?.inputValue, 10 * 25.4)
        XCTAssertNil(pasted[0].sharedName, "the shared name stays with its own page")
        XCTAssertEqual(String(pasted[1].richText.characters), "Take half of back armhole =")
    }

    func testPlainTextForOtherApps() {
        let sheetBlock = Block(kind: .measurements, order: 0)
        sheetBlock.sheet = MeasurementSheet(rows: [
            SheetRow(key: "front_armhole", label: "Front armhole", inputValue: 5 * 25.4)
        ])
        let textBlock = Block(kind: .text, order: 1)
        textBlock.richText = AttributedString("Instruction")
        XCTAssertEqual(BlockClip(blocks: [sheetBlock, textBlock]).plainText,
                       "Measurements\nFront armhole: 5\"\n\nInstruction")
    }

    func testRejectsJunk() {
        XCTAssertNil(BlockClip.decode(Data("hello".utf8)))
        XCTAssertNil(BlockClip.decode(BlockClip(blocks: []).encoded()!), "an empty clip pastes nothing")
    }
}
