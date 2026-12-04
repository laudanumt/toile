import XCTest
@testable import ToileCore

final class FormulaDisplayTests: XCTestCase {

    private var sheet: MeasurementSheet { MeasurementTemplates.sleeveDraft.sheet }

    private func shown(_ formula: String) -> String {
        FormulaDisplay.humanReadable(formula, in: sheet)
    }

    /// The whole point: a reader sees the row names they see everywhere else.
    func testKeysBecomeRowLabels() {
        XCTAssertEqual(shown("ah_front + ah_back"), "Front armhole + Back armhole")
        XCTAssertEqual(shown("ah_total / 3"), "Armhole total \u{00F7} 3")
        XCTAssertEqual(shown("ah_back - ease"), "Back armhole \u{2212} Sleeve cap ease")
    }

    func testOperatorsUseTheSignsUsedOnPaper() {
        XCTAssertEqual(shown("circumference * top_share"),
                       "Sleeve circumference \u{00D7} Top sleeve share")
        XCTAssertTrue(shown("ah_back - ease").contains("\u{2212}"), "a true minus, not a hyphen")
        XCTAssertFalse(shown("circumference * top_share").contains("*"))
        XCTAssertFalse(shown("ah_total / 3").contains("/"))
    }

    func testBracketsAndNesting() {
        XCTAssertEqual(shown("(sleeve_length - cap_height)/2 - 1"),
                       "(Sleeve length \u{2212} Sleeve cap height) \u{00F7} 2 \u{2212} 1")
    }

    func testFunctionsKeepTheirBracketAttached() {
        XCTAssertEqual(shown("round8(ah_front)"), "round8(Front armhole)")
        XCTAssertEqual(shown("if(ah_front > 10, 1, 2)"), "if(Front armhole > 10, 1, 2)")
    }

    func testUnitsAreLeftAsWritten() {
        XCTAssertTrue(shown("ah_back - 3/8in").contains("3/8") || shown("ah_back - 3/8in").contains("0.375"))
    }

    /// A name the sheet does not know is left alone rather than silently dropped.
    func testUnknownNamesSurviveUntouched() {
        XCTAssertEqual(shown("mystery + 1"), "mystery + 1")
        XCTAssertEqual(FormulaDisplay.unresolvedNames("mystery + ah_front", in: sheet), ["mystery"])
        XCTAssertTrue(FormulaDisplay.unresolvedNames("ah_front + ah_back", in: sheet).isEmpty)
    }

    func testNonsenseIsReturnedUnchangedRatherThanMangled() {
        XCTAssertEqual(shown("ah_front +"), "Front armhole +")
        XCTAssertEqual(shown("$$$"), "$$$")
        XCTAssertEqual(shown(""), "")
    }

    /// Every formula in the shipped template must read cleanly, with no keys left.
    func testNoUnderscoredKeysLeakIntoTheTemplateDisplay() {
        for row in sheet.rows {
            guard let formula = row.formula else { continue }
            let display = shown(formula)
            XCTAssertFalse(display.contains("_"),
                           "key leaked into display for \(row.label): \(display)")
        }
    }
}
