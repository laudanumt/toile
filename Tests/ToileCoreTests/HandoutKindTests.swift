import XCTest
@testable import ToileCore

/// A handout is whatever its blocks add up to. These pin down the order the
/// signals are read in, because pages mix: a collection plan carries a table and
/// a fitting carries images, and reading the first block alone miscalls both.
final class HandoutKindTests: XCTestCase {

    func testAPlainPageIsADocument() {
        XCTAssertEqual(HandoutKind.of(blocks: [.heading, .text]), .document)
        XCTAssertEqual(HandoutKind.of(blocks: []), .document)
    }

    func testEachBlockNamesItsKind() {
        XCTAssertEqual(HandoutKind.of(blocks: [.patternCard]), .patternCard)
        XCTAssertEqual(HandoutKind.of(blocks: [.sewing]), .sewing)
        XCTAssertEqual(HandoutKind.of(blocks: [.measurements]), .measurements)
        XCTAssertEqual(HandoutKind.of(blocks: [.table]), .table)
        XCTAssertEqual(HandoutKind.of(blocks: [.looks]), .collection)
        XCTAssertEqual(HandoutKind.of(blocks: [.timeline]), .collection)
    }

    func testACollectionPlanIsNotMistakenForATable() {
        // Its own template carries a text block, images, looks and two tables.
        let plan: [BlockKind] = [.text, .heading, .image, .image, .looks, .table, .timeline]
        XCTAssertEqual(HandoutKind.of(blocks: plan, title: "Collection"), .collection)
    }

    func testAFittingIsKnownByItsTitle() {
        // A fitting has no block of its own: a table, photos and notes.
        let fitting: [BlockKind] = [.table, .heading, .image, .image, .table, .heading, .text]
        XCTAssertEqual(HandoutKind.of(blocks: fitting, title: "Fitting \u{00B7} Dec 4, 2026"), .fitting)
        // The same blocks without that title are just a table.
        XCTAssertEqual(HandoutKind.of(blocks: fitting, title: "Notes"), .table)
    }

    func testAPatternCardWinsOverEverythingElse() {
        XCTAssertEqual(HandoutKind.of(blocks: [.text, .table, .measurements, .patternCard],
                                      title: "Fitting"), .patternCard)
    }

    func testAMeasurementsPageWithANoteIsStillMeasurements() {
        XCTAssertEqual(HandoutKind.of(blocks: [.measurements, .text]), .measurements)
    }

    func testEveryKindNamesAnIconAndATitle() {
        for kind in HandoutKind.allCases {
            XCTAssertTrue(kind.iconAsset.hasPrefix("icon.handout."), kind.rawValue)
            XCTAssertFalse(kind.title.isEmpty, kind.rawValue)
            XCTAssertFalse(kind.symbol.isEmpty, kind.rawValue)
        }
    }
}
