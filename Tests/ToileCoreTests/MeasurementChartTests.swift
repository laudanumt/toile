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
        // 28 measurements plus the three group headings.
        XCTAssertEqual(table.rows.count, 31)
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

    func testEveryMeasurementRowIsFilled() {
        for row in chart().rows where !row.isHeading {
            XCTAssertFalse(row.cells.dropFirst().contains(""), "empty cell in \(row.cells[0])")
        }
    }

    func testTheThreeGroupRowsAreHeadings() {
        let rows = chart().rows
        let headings = rows.enumerated().filter { $0.element.isHeading }
        XCTAssertEqual(headings.map { $0.element.cells[0] }, ["CIRCUMFERENCE", "LEG", "LENGTH"])
        // Where the card puts them: the circumferences first, then the leg block,
        // then the lengths.
        XCTAssertEqual(headings.map { $0.offset }, [0, 19, 23])
        XCTAssertTrue(rows.filter { !$0.isHeading }.allSatisfy { !$0.cells[0].isEmpty })
    }
}
