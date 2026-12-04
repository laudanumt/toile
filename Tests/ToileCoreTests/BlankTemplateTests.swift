import XCTest
@testable import ToileCore

final class BlankTemplateTests: XCTestCase {

    private let forms = [MeasurementTemplates.womensModel, MeasurementTemplates.mensModel]

    func testBothFormsArrriveCompletelyBlank() {
        for form in forms {
            for row in form.sheet.rows {
                XCTAssertNil(row.inputValue, "\(form.name): \(row.label) should start empty")
                XCTAssertNil(row.formula, "\(form.name): \(row.label) should be typed in, not derived")
            }
        }
    }

    func testFormsAreInInches() {
        for form in forms {
            XCTAssertEqual(form.sheet.workingUnit, .inch)
            XCTAssertEqual(form.sheet.displayUnit, .inch)
        }
    }

    /// Blank means blank: an unmeasured row shows a dash, never 0.
    func testBlankRowsReadAsUnmeasuredNotZero() {
        let sheet = MeasurementTemplates.womensModel.sheet
        let solution = sheet.solve()
        for row in sheet.rows {
            XCTAssertNil(solution.values[row.key], "\(row.label) should have no value")
            XCTAssertTrue(sheet.isAwaiting(row.key, in: solution), "\(row.label) should read as unmeasured")
            XCTAssertEqual(sheet.displayText(for: row.key, in: solution), "\u{2014}")
        }
    }

    /// A formula resting on an unmeasured row must not quietly compute with zero.
    func testFormulasWaitRatherThanComputeWithZero() {
        var sheet = MeasurementTemplates.womensModel.sheet
        sheet.rows.append(SheetRow(key: "half_bust", label: "Half bust", formula: "total_bust / 2"))
        var solution = sheet.solve()
        XCTAssertNil(solution.values["half_bust"])
        XCTAssertTrue(sheet.isAwaiting("half_bust", in: solution))

        if let i = sheet.rows.firstIndex(where: { $0.key == "total_bust" }) {
            sheet.rows[i].inputValue = 36 * millimetresPerInch
        }
        solution = sheet.solve()
        XCTAssertEqual(solution.values["half_bust"]!.n, 18 * millimetresPerInch, accuracy: 1e-9)
    }

    func testWomensFormCoversTheWholePaperForm() {
        let labels = MeasurementTemplates.womensModel.sheet.rows.map(\.label)
        for expected in ["Total bust", "Total under bust", "Bust point to bust point",
                         "Total high hip (3in below waist)", "Crotch length from CFW to CBW",
                         "Wrist circumference"] {
            XCTAssertTrue(labels.contains(expected), "missing \(expected)")
        }
        XCTAssertEqual(labels.count, 31)
    }

    func testMensFormCoversTheWholePaperForm() {
        let labels = MeasurementTemplates.mensModel.sheet.rows.map(\.label)
        for expected in ["Total chest", "Total waist above belly button",
                         "Total waist at lower waist level", "Thigh circumference"] {
            XCTAssertTrue(labels.contains(expected), "missing \(expected)")
        }
        XCTAssertFalse(labels.contains("Total bust"), "the menswear form measures chest, not bust")
        XCTAssertEqual(labels.count, 25)
    }
}
