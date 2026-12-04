import XCTest
@testable import ToileCore

final class FittingTemplateTests: XCTestCase {

    func testFittingPageHasItsParts() {
        let blocks = PageTemplates.fitting.makeBlocks()
        XCTAssertEqual(blocks.map(\.kind), [.table, .heading, .image, .image, .table, .heading, .text])
        XCTAssertEqual(blocks.first?.table?.rows.first?.cells.first, "Date")
        XCTAssertEqual(blocks[4].table?.columns.map(\.title), ["Where", "What is wrong", "Change"])
        XCTAssertEqual(blocks.map(\.order), Array(0..<blocks.count))
    }

    func testFittingTitleCarriesTheDate() {
        let date = DateComponents(calendar: .current, year: 2026, month: 12, day: 4).date!
        let title = PageTemplates.fitting.newTitle(on: date)
        XCTAssertTrue(title.hasPrefix("Fitting \u{00B7} "))
        XCTAssertTrue(title.contains("2026"))
        XCTAssertEqual(PageTemplates.patternCard.newTitle(on: date), "Pattern card")
    }
}
