import XCTest
@testable import ToileCore

/// Building a formula by tapping: what a tapped row or sign looks like once it
/// lands in the text, and where the cursor goes next.
final class FormulaEditingTests: XCTestCase {

    func testAOneWordNameGoesInBareAndALongerOneInBrackets() {
        XCTAssertEqual(FormulaEditing.reference(to: "bust"), "bust")
        XCTAssertEqual(FormulaEditing.reference(to: "ah_front"), "ah_front")
        XCTAssertEqual(FormulaEditing.reference(to: "Front armhole"), "[Front armhole]")
        XCTAssertEqual(FormulaEditing.reference(to: "Row 3"), "[Row 3]")
        XCTAssertEqual(FormulaEditing.reference(to: "  Bust  "), "Bust")
    }

    func testInsertingAtTheEnd() {
        let r = FormulaEditing.insert("[Front armhole]", into: "", at: 0)
        XCTAssertEqual(r.text, "[Front armhole]")
        XCTAssertEqual(r.cursor, 15)
    }

    func testInsertingPutsASpaceWhereTwoWordsWouldRunTogether() {
        let r = FormulaEditing.insert("/", into: "bust", at: 4)
        XCTAssertEqual(r.text, "bust /")
        let n = FormulaEditing.insert("2", into: r.text, at: r.cursor)
        XCTAssertEqual(n.text, "bust / 2")
        XCTAssertEqual(n.cursor, 8)
    }

    func testInsertingInTheMiddleLeavesTheRestAlone() {
        let r = FormulaEditing.insert("+", into: "bust 2", at: 5)
        XCTAssertEqual(r.text, "bust + 2")
        // The cursor sits straight after the sign, before the space.
        XCTAssertEqual(r.cursor, 6)
    }

    func testNoStraySpaceBeforeAClosingBracket() {
        let r = FormulaEditing.insert(")", into: "(bust / 2", at: 9)
        XCTAssertEqual(r.text, "(bust / 2)")
    }

    func testNoStraySpaceAfterAnOpeningBracket() {
        let r = FormulaEditing.insert("bust", into: "(", at: 1)
        XCTAssertEqual(r.text, "(bust")
    }

    func testBackspaceTakesOneCharacterAndStopsAtTheStart() {
        let r = FormulaEditing.backspace("bust /", at: 6)
        XCTAssertEqual(r.text, "bust ")
        XCTAssertEqual(r.cursor, 5)
        XCTAssertEqual(FormulaEditing.backspace("", at: 0).text, "")
    }

    func testARowCannotBeBuiltFromItself() {
        let a = SheetRow(key: "a", label: "A")
        let b = SheetRow(key: "b", label: "B")
        XCTAssertFalse(FormulaEditing.canReference(a, from: a))
        XCTAssertTrue(FormulaEditing.canReference(b, from: a))
    }

    /// A formula built entirely by tapping has to solve, or the tapping is a lie.
    func testAFormulaBuiltByTappingSolves() {
        var text = ""
        var cursor = 0
        for piece in [FormulaEditing.reference(to: "Front armhole"), "/", "3"] {
            let r = FormulaEditing.insert(piece, into: text, at: cursor)
            text = r.text; cursor = r.cursor
        }
        XCTAssertEqual(text, "[Front armhole] / 3")

        let sheet = MeasurementSheet(rows: [
            SheetRow(key: "front_armhole", label: "Front armhole", inputValue: 90 * millimetresPerInch),
            SheetRow(key: "out", label: "Out", formula: text)
        ], workingUnit: .inch, displayUnit: .inch)
        let solution = sheet.solve()
        XCTAssertNil(solution.errors["out"])
        XCTAssertEqual((solution.values["out"]?.n ?? 0) / millimetresPerInch, 30, accuracy: 0.001)
    }
}
