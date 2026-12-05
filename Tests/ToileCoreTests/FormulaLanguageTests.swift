import XCTest
@testable import ToileCore

/// One language, two places. A formula field used to understand only symbols and
/// answered "Unexpected “armhole”" to anything written in words; these cover the
/// words now working there, and the symbols still working exactly as before.
final class FormulaLanguageTests: XCTestCase {

    private func sheet(_ extra: [SheetRow] = []) -> MeasurementSheet {
        MeasurementSheet(rows: [
            SheetRow(key: "front_armhole", label: "Front armhole", inputValue: 100 * millimetresPerInch),
            SheetRow(key: "bust", label: "Bust", inputValue: 90 * millimetresPerInch)
        ] + extra, workingUnit: .inch, displayUnit: .inch)
    }

    /// Inches, to the eighth, for comparing a solved row.
    private func inches(_ sheet: MeasurementSheet, _ key: String) -> Double {
        guard let v = sheet.solve().values[key] else { return .nan }
        return v.n / millimetresPerInch
    }

    // MARK: words

    func testWordOperatorDividesLikeASlash() {
        var s = sheet()
        s.rows.append(SheetRow(key: "row_3", label: "Row 3", formula: "Front armhole divide 3"))
        XCTAssertNil(s.solve().errors["row_3"])
        XCTAssertEqual(inches(s, "row_3"), 100.0 / 3, accuracy: 0.001)
    }

    func testEveryWordOperator() {
        let cases: [(String, Double)] = [
            ("Front armhole divided by 4", 25),
            ("Front armhole over 2", 50),
            ("Front armhole times 2", 200),
            ("Front armhole multiplied by 3", 300),
            ("Front armhole plus Bust", 190),
            ("Front armhole minus Bust", 10),
            ("Front armhole less Bust", 10),
            ("half of Front armhole", 50),
            ("a third of Front armhole", 100.0 / 3),
            ("quarter of Front armhole", 25),
            ("twice Front armhole", 200)
        ]
        for (formula, expected) in cases {
            var s = sheet()
            s.rows.append(SheetRow(key: "out", label: "Out", formula: formula))
            XCTAssertNil(s.solve().errors["out"], formula)
            XCTAssertEqual(inches(s, "out"), expected, accuracy: 0.001, formula)
        }
    }

    func testMultiWordNameNeedsNoBrackets() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "Front armhole / 3"))
        XCTAssertNil(s.solve().errors["out"])
        XCTAssertEqual(inches(s, "out"), 100.0 / 3, accuracy: 0.001)
    }

    func testNamesMatchWhateverTheCase() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "FRONT ARMHOLE divide 2"))
        XCTAssertNil(s.solve().errors["out"])
        XCTAssertEqual(inches(s, "out"), 50, accuracy: 0.001)
    }

    func testWordsAndBracketsTogether() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "half of [Front armhole] + 2\""))
        XCTAssertNil(s.solve().errors["out"])
        XCTAssertEqual(inches(s, "out"), 52, accuracy: 0.001)
    }

    // MARK: symbols, unchanged

    func testSymbolicFormulasAreLeftExactlyAsTheyWere() {
        let names = ["Front armhole", "Bust", "bust"]
        for formula in ["[Front armhole] / 3", "bust/2 - 1/4\"", "bust/8 + 10.5",
                        "(bust + 2in) * 2", "max(bust, 10in)"] {
            XCTAssertEqual(FormulaLanguage.normalise(formula, names: names, resolves: { _ in true }),
                           .unchanged, formula)
        }
    }

    func testTheOldBracketFormStillSolves() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "[Front armhole] / 3"))
        XCTAssertNil(s.solve().errors["out"])
        XCTAssertEqual(inches(s, "out"), 100.0 / 3, accuracy: 0.001)
    }

    func testBareFractionAndUnitsSurvive() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "bust/2 - 1/4\""))
        XCTAssertNil(s.solve().errors["out"])
        XCTAssertEqual(inches(s, "out"), 44.75, accuracy: 0.001)
    }

    // MARK: a name that is not there

    func testUnknownNameSaysSoAndOffersTheClosest() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "Front armhol divide 3"))
        let error = s.solve().errors["out"]
        guard case .noRowCalled(let name, let nearest) = error else {
            return XCTFail("expected noRowCalled, got \(String(describing: error))")
        }
        XCTAssertEqual(name, "front armhol")
        XCTAssertEqual(nearest, "Front armhole")
        XCTAssertEqual(error?.errorDescription,
                       "No row called \u{201C}front armhol\u{201D}. Did you mean \u{201C}Front armhole\u{201D}?")
    }

    func testNothingCloseIsOfferedWhenNothingIsClose() {
        XCTAssertNil(FormulaLanguage.nearest(to: "zebra", in: ["Front armhole", "Bust"]))
    }

    func testABrokenFormulaKeepsItsOwnError() {
        var s = sheet()
        s.rows.append(SheetRow(key: "out", label: "Out", formula: "(bust + 2"))
        XCTAssertEqual(s.solve().errors["out"], .missingClosingParen)
    }

    // MARK: the handout side reads the same language

    func testAHandoutLineAndAFormulaFieldAgree() {
        let calc = PlainCalc(values: ["front armhole": .length(100 * millimetresPerInch)],
                             names: ["Front armhole"])
        XCTAssertEqual(calc.formula(for: "Front armhole divide 3 ="), "([front armhole]) / 3")
    }
}
