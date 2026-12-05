import XCTest
@testable import ToileCore

final class ListViewModeTests: XCTestCase {

    func testDefaultIsList() {
        XCTAssertEqual(ListViewModes.mode(for: "handouts", in: ""), .list)
    }

    func testEachPlaceKeepsItsOwnChoice() {
        var raw = ListViewModes.setting(.gallery, for: "handouts", in: "")
        raw = ListViewModes.setting(.gallery, for: "project.ABC", in: raw)
        XCTAssertEqual(ListViewModes.mode(for: "handouts", in: raw), .gallery)
        XCTAssertEqual(ListViewModes.mode(for: "project.ABC", in: raw), .gallery)
        XCTAssertEqual(ListViewModes.mode(for: "inbox", in: raw), .list)
        raw = ListViewModes.setting(.list, for: "handouts", in: raw)
        XCTAssertEqual(ListViewModes.mode(for: "handouts", in: raw), .list)
        XCTAssertEqual(ListViewModes.mode(for: "project.ABC", in: raw), .gallery)
        XCTAssertFalse(raw.contains("handouts="), "list is the default, so it is not stored")
    }

    func testCardSymbolFollowsTheTemplate() {
        let fitting = PageTemplates.fitting.makeBlocks()
        XCTAssertEqual(HandoutThumbnail.symbol(for: fitting), PageTemplates.fitting.symbol)
        let card = PageTemplates.patternCard.makeBlocks()
        XCTAssertEqual(HandoutThumbnail.symbol(for: card), PageTemplates.patternCard.symbol)
        XCTAssertEqual(HandoutThumbnail.symbol(for: []), "doc.text")
    }
}
