import XCTest
@testable import ToileCore

/// The chart is a reference Tj drafts from, so the figures are pinned here. If a
/// later edit changes a number, this fails rather than quietly handing him a
/// wrong measurement.
final class MeasurementChartTests: XCTestCase {

    private func chart() -> TableData {
        let blocks = PageTemplates.maleChart.makeBlocks()
        return blocks.compactMap(\.table).first!
    }

    func testSizesAndShape() {
        let table = chart()
        XCTAssertEqual(table.columns.map(\.title), ["Measurement", "36", "38", "40", "42", "44"])
        // 28 measurements, three named groups, and the card's unnamed rule.
        XCTAssertEqual(table.rows.count, 32)
        XCTAssertTrue(table.rows.allSatisfy { $0.cells.count == 6 })
    }

    func testSpotValuesAsPrinted() {
        let rows = Dictionary(uniqueKeysWithValues: chart().rows.map { ($0.cells[0], $0.cells) })
        XCTAssertEqual(rows["Chest"]?[1...], ["38", "40", "42", "44", "46"][...])
        XCTAssertEqual(rows["Shoulder slope \u{2014} back"]?[1], "16 3/16")
        XCTAssertEqual(rows["Shoulder slope \u{2014} front"]?[5], "18 11/16")
        XCTAssertEqual(rows["Crotch depth (rise)"]?[5], "11")
        // Printed as it stands on the card, grading error and all.
        XCTAssertEqual(rows["Full length \u{2014} back"]?[2], "18 3/4")
    }

    func testGroupsFollowTheCardsRules() {
        let rows = chart().rows
        let named = rows.filter(\.isNamedHeading).map { $0.cells[0] }
        XCTAssertEqual(named, ["CIRCUMFERENCE", "LEG", "LENGTH"])
        // The girths are the only rows under CIRCUMFERENCE; the card rules a line
        // after Hip and names nothing after it.
        let labels = rows.map { $0.cells[0] }
        let start = labels.firstIndex(of: "CIRCUMFERENCE")!
        let brk = rows.firstIndex { $0.isHeading && !$0.isNamedHeading }!
        XCTAssertEqual(labels[(start + 1)..<brk], ["Chest", "Waist", "Hip"][...])
        XCTAssertEqual(labels[brk + 1], "Full length \u{2014} back")
    }

    func testEveryMeasurementRowIsFilled() {
        for row in chart().rows where !row.isHeading {
            XCTAssertFalse(row.cells.dropFirst().contains(""), "empty cell in \(row.cells[0])")
        }
    }

    func testTheThreeGroupRowsAreHeadings() {
        let rows = chart().rows
        let headings = rows.enumerated().filter { $0.element.isNamedHeading }
        XCTAssertEqual(headings.map { $0.element.cells[0] }, ["CIRCUMFERENCE", "LEG", "LENGTH"])
        // Where the card puts them: the three girths, the card's own unnamed rule
        // after Hip, then the leg block and the lengths.
        XCTAssertEqual(headings.map { $0.offset }, [0, 20, 24])
        XCTAssertEqual(rows.filter { $0.isHeading && !$0.isNamedHeading }.count, 1)
        XCTAssertTrue(rows.filter { !$0.isHeading }.allSatisfy { !$0.cells[0].isEmpty })
    }
}
