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

    /// A card with no picture falls back to the page's own kind, which is worked
    /// out in HandoutKind now rather than in the thumbnail code.
    func testCardFallsBackToThePagesOwnKind() {
        func kind(_ template: PageTemplate) -> HandoutKind {
            HandoutKind.of(blocks: template.makeBlocks().map(\.kind), title: template.newTitle())
        }
        XCTAssertEqual(kind(PageTemplates.fitting), .fitting)
        XCTAssertEqual(kind(PageTemplates.patternCard), .patternCard)
        XCTAssertEqual(kind(PageTemplates.collection), .collection)
        XCTAssertEqual(HandoutKind.of(blocks: []), .document)
    }
}
