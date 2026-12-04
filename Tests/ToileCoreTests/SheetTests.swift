import XCTest
@testable import ToileCore

final class SheetTests: XCTestCase {

    private func row(_ key: String, _ label: String, formula: String? = nil,
                     mm: Double? = nil, kind: ValueKind = .length) -> SheetRow {
        SheetRow(key: key, label: label, formula: formula, inputValue: mm, kind: kind)
    }

    func testReferencesByBracketedLabel() {
        let sheet = MeasurementSheet(rows: [
            row("bust", "Bust", mm: 960),
            row("back_width", "Back width", formula: "[Bust]/8 + 5.5"),
            row("armhole", "Armhole depth", formula: "[Back width] + 2")
        ], workingUnit: .cm, displayUnit: .cm)
        let s = sheet.solve()
        XCTAssertTrue(s.errors.isEmpty, "\(s.errors)")
        XCTAssertEqual(s.values["back_width"]!.n, 175.0, accuracy: 1e-9)
        XCTAssertEqual(s.values["armhole"]!.n, 195.0, accuracy: 1e-9)
    }

    func testRowsMayBeDeclaredOutOfOrder() {
        let sheet = MeasurementSheet(rows: [
            row("c", "C", formula: "b + 1"),
            row("b", "B", formula: "a * 2"),
            row("a", "A", mm: 100)
        ], workingUnit: .cm, displayUnit: .cm)
        let s = sheet.solve()
        XCTAssertTrue(s.errors.isEmpty, "\(s.errors)")
        XCTAssertEqual(s.values["b"]!.n, 200.0, accuracy: 1e-9)
        XCTAssertEqual(s.values["c"]!.n, 210.0, accuracy: 1e-9)
    }

    func testCircularFormulasAreCaughtAndNamed() {
        let sheet = MeasurementSheet(rows: [
            row("x", "X", formula: "y + 1"),
            row("y", "Y", formula: "x + 1")
        ])
        let s = sheet.solve()
        XCTAssertNotNil(s.errors["x"])
        XCTAssertNotNil(s.errors["y"])
        if case .circularFormula(let names)? = s.errors["x"] {
            XCTAssertTrue(names.contains("X") && names.contains("Y"), "error should name the rows: \(names)")
        } else {
            XCTFail("expected a circular-formula error, got \(String(describing: s.errors["x"]))")
        }
    }

    func testSelfReferenceIsCircular() {
        let s = MeasurementSheet(rows: [row("x", "X", formula: "x + 1")]).solve()
        XCTAssertNotNil(s.errors["x"])
    }

    func testUnknownReferenceIsReported() {
        let s = MeasurementSheet(rows: [row("x", "X", formula: "nope + 1")]).solve()
        XCTAssertNotNil(s.errors["x"])
    }

    /// One broken row must not blank the whole sheet while you are still typing.
    func testABrokenRowDoesNotStopTheOthers() {
        let sheet = MeasurementSheet(rows: [
            row("bust", "Bust", mm: 960),
            row("good", "Good", formula: "bust/2"),
            row("bad", "Bad", formula: "bust * bust"),
            row("downstream", "Downstream", formula: "bad + 1")
        ])
        let s = sheet.solve()
        XCTAssertEqual(s.values["good"]!.n, 480.0, accuracy: 1e-9)
        XCTAssertNotNil(s.errors["bad"])
        XCTAssertNotNil(s.errors["downstream"], "a row downstream of a broken one is marked, not silently zero")
        XCTAssertNil(s.values["downstream"])
    }

    /// The fix for the hole the reference implementation exposed: a formula whose
    /// branches are bare numbers still produces a measurement, because the row says so.
    func testBareNumberResultBecomesAMeasurementInAMeasurementRow() {
        let sheet = MeasurementSheet(rows: [
            row("bust_e", "Bust with ease", mm: 980),
            row("dart", "Front dart", formula: "if(bust_e > 90, 7, 5.5)")
        ], workingUnit: .cm, displayUnit: .cm)
        let s = sheet.solve()
        XCTAssertEqual(s.values["dart"]!.kind, .length)
        XCTAssertEqual(s.values["dart"]!.n, 70.0, accuracy: 1e-9)
    }

    func testNumberRowRejectsAMeasurementFormula() {
        let sheet = MeasurementSheet(rows: [
            row("bust", "Bust", mm: 960),
            row("oops", "Oops", formula: "bust + 1", kind: .scalar)
        ])
        XCTAssertNotNil(sheet.solve().errors["oops"])
    }

    func testScalarInputUsedAsAMultiplier() {
        let sheet = MeasurementSheet(rows: [
            row("bust", "Bust", mm: 960),
            row("ease", "Ease factor", mm: 1.05, kind: .scalar),
            row("half", "Half bust with ease", formula: "bust/2*ease")
        ])
        XCTAssertEqual(sheet.solve().values["half"]!.n, 504.0, accuracy: 1e-9)
    }

    func testChangingOneInputRecalculatesDownstream() {
        var sheet = MeasurementSheet(rows: [
            row("bust", "Bust", mm: 920),
            row("ease", "Bust ease", mm: 60),
            row("bust_e", "Bust with ease", formula: "bust + ease"),
            row("quarter", "Quarter bust", formula: "bust_e/4"),
            row("ad", "Armhole depth", formula: "bust_e/8 + 7.5")
        ], workingUnit: .cm, displayUnit: .cm)
        var s = sheet.solve()
        XCTAssertEqual(s.values["bust_e"]!.n, 980.0, accuracy: 1e-9)
        XCTAssertEqual(s.values["quarter"]!.n, 245.0, accuracy: 1e-9)
        XCTAssertEqual(s.values["ad"]!.n, 197.5, accuracy: 1e-9)

        sheet.rows[0].inputValue = 1000
        s = sheet.solve()
        XCTAssertEqual(s.values["bust_e"]!.n, 1060.0, accuracy: 1e-9)
        XCTAssertEqual(s.values["quarter"]!.n, 265.0, accuracy: 1e-9)
        XCTAssertEqual(s.values["ad"]!.n, 207.5, accuracy: 1e-9)
        XCTAssertEqual(s.values["ease"]!.n, 60.0, accuracy: 1e-9, "inputs are untouched")
    }

    /// Switching units must change only what is shown.
    func testUnitToggleDoesNotAlterStoredValues() {
        var sheet = MeasurementSheet(rows: [
            row("chest", "Chest", mm: 960),
            row("ad", "Armhole depth", formula: "chest/8 + 10.5")
        ], workingUnit: .cm, displayUnit: .cm)

        let metric = sheet.solve()
        XCTAssertEqual(sheet.displayText(for: "ad", in: metric), "22.5 cm")

        sheet.displayUnit = .inch
        let imperial = sheet.solve()
        XCTAssertEqual(imperial.values["ad"]!.n, 225.0, accuracy: 1e-9, "the number itself is unchanged")
        XCTAssertEqual(sheet.displayText(for: "ad", in: imperial), "8\u{215E}\"")
    }

    /// Coursework here is written in inches and eighths, so that is the default.
    /// The previous default was centimetres; this test exists so a change of mind
    /// shows up as a failure rather than as quietly wrong arithmetic.
    func testNewSheetsDefaultToInches() {
        let sheet = MeasurementSheet()
        XCTAssertEqual(sheet.workingUnit, .inch)
        XCTAssertEqual(sheet.displayUnit, .inch)
        XCTAssertEqual(sheet.precision, .eighth)
    }

    /// With an inch working unit, a bare number in a formula means inches.
    func testBareNumbersFollowTheWorkingUnit() {
        let inInches = MeasurementSheet(rows: [
            row("ah", "AH", mm: 10 * millimetresPerInch),
            row("total", "Total", formula: "ah + 1")
        ], workingUnit: .inch, displayUnit: .inch).solve()
        XCTAssertEqual(inInches.values["total"]!.n, 11 * millimetresPerInch, accuracy: 1e-9)

        let inCentimetres = MeasurementSheet(rows: [
            row("ah", "AH", mm: 100),
            row("total", "Total", formula: "ah + 1")
        ], workingUnit: .cm, displayUnit: .cm).solve()
        XCTAssertEqual(inCentimetres.values["total"]!.n, 110, accuracy: 1e-9)
    }

    func testKeyGeneration() {
        XCTAssertEqual(SheetRow.makeKey(from: "Back width"), "back_width")
        XCTAssertEqual(SheetRow.makeKey(from: "  Nape to waist  "), "nape_to_waist")
        XCTAssertEqual(SheetRow.makeKey(from: "1/2 bust"), "r1_2_bust")
        XCTAssertEqual(SheetRow.makeKey(from: "Bust", existing: ["bust"]), "bust_2")
        XCTAssertEqual(SheetRow.makeKey(from: "???"), "row")
    }
}
