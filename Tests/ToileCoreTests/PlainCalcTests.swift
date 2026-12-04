import XCTest
import SwiftUI
@testable import ToileCore

final class PlainCalcTests: XCTestCase {

    /// A page like Tj's: front armhole 5″, back armhole 10″, working in inches.
    private func page(front: Double = 5, back: Double = 10) -> PlainCalc {
        let sheet = MeasurementSheet(rows: [
            SheetRow(key: "front_armhole", label: "Front armhole", inputValue: front * 25.4),
            SheetRow(key: "back_armhole", label: "Back armhole", inputValue: back * 25.4)
        ], displayUnit: .inch, precision: .eighth)
        return PlainCalc.forPage(sheets: [sheet])
    }

    private let gap = "\u{2003}"

    func testTheWayTjWritesIt() {
        let calc = page()
        XCTAssertEqual(calc.evaluate("1.  Take half of front armhole and add two inches ="),
                       .answer("4½\"", working: "5\" ÷ 2 + 2\""))
        XCTAssertEqual(calc.evaluate("2. Take half of back armhole and add two inches ="),
                       .answer("7\"", working: "10\" ÷ 2 + 2\""))
    }

    func testDivideMultiplyAndChains() {
        let calc = page()
        XCTAssertEqual(calc.evaluate("Front armhole divided by 4, add 1, times 2 ="),
                       .answer("4½\"", working: "(5\" ÷ 4 + 1) × 2"))
        XCTAssertEqual(calc.evaluate("back armhole times 3 ="), .answer("30\"", working: "10\" × 3"))
        XCTAssertEqual(calc.evaluate("3 times front armhole ="), .answer("15\"", working: "5\" × 3"))
        XCTAssertEqual(calc.answer(for: "back armhole / 4 ="), "2½\"")
        XCTAssertEqual(calc.answer(for: "front armhole x 2 ="), "10\"")
    }

    func testOtherPhrasings() {
        let calc = page()
        XCTAssertEqual(calc.answer(for: "back armhole minus 2 ="), "8\"")
        XCTAssertEqual(calc.answer(for: "subtract 2 inches from back armhole ="), "8\"")
        XCTAssertEqual(calc.answer(for: "a third of back armhole ="), calc.answer(for: "back armhole / 3 ="))
        XCTAssertEqual(calc.answer(for: "twice front armhole ="), "10\"")
        XCTAssertEqual(calc.answer(for: "front armhole plus back armhole ="), "15\"")
        XCTAssertEqual(calc.answer(for: "half of back armhole and add 1 1/2 ="), "6½\"")
        XCTAssertEqual(calc.answer(for: "Back AH − 2″ ="), "8\"", "shorthand and typographic symbols")
    }

    func testSaysWhatItCannotFind() {
        let calc = page()
        XCTAssertEqual(calc.evaluate("half of sleeve cap ="), .unknown("sleeve cap"))
        XCTAssertEqual(calc.evaluate("half of ="), .unreadable)
        XCTAssertNil(calc.evaluate("no equals sign here"))
        XCTAssertNil(calc.evaluate("3. ="), "nothing written yet")
    }

    func testFillingWritesAnswersAndWorkingAndUpdatesThem() {
        let text = "1. Take half of front armhole and add two inches =\n2. Take half of back armhole and add two inches =\n3."
        let filled = page().fill(text)
        XCTAssertEqual(filled, "1. Take half of front armhole and add two inches = 4½\"\(gap)5\" ÷ 2 + 2\"\n2. Take half of back armhole and add two inches = 7\"\(gap)10\" ÷ 2 + 2\"\n3.")

        // The armhole changes: the answer and working follow, nothing piles up.
        let again = page(front: 9).fill(filled)
        XCTAssertTrue(again.hasPrefix("1. Take half of front armhole and add two inches = 6½\"\(gap)9\" ÷ 2 + 2\"\n"), again)
        XCTAssertEqual(page(front: 9).fill(again), again, "filling twice changes nothing")
    }

    func testNotesAreReplacedOnceTheMeasurementExists() {
        let missing = page().fill("half of sleeve cap =")
        XCTAssertEqual(missing, "half of sleeve cap = ? can't find \"sleeve cap\"")
        let sheet = MeasurementSheet(rows: [SheetRow(key: "sleeve_cap", label: "Sleeve cap", inputValue: 6 * 25.4)])
        XCTAssertEqual(PlainCalc.forPage(sheets: [sheet]).fill(missing), "half of sleeve cap = 3\"\(gap)6\" ÷ 2")
    }

    func testOwnWordsAfterEqualsAreLeftAlone() {
        let text = "half of back armhole = see the sleeve page"
        XCTAssertEqual(page().fill(text), text)
    }

    func testMarksNamesAndMathButSavesWithoutThem() {
        let calc = page()
        let line = "Take half of Back AH and add two inches ="
        let marks = calc.marks(in: line)
        XCTAssertEqual(marks.names.map { String(line[$0]) }, ["Back AH"])
        XCTAssertEqual(marks.math.map { String(line[$0]) }, ["half of", "add two inches"])

        var text = AttributedString(line)
        calc.fill(&text)
        XCTAssertTrue(text.runs.contains { $0.backgroundColor != nil }, "the name is tinted")
        XCTAssertTrue(text.runs.contains { $0.foregroundColor != nil }, "the working is grey")
        let saved = PlainCalc.stripStyling(text)
        XCTAssertFalse(saved.runs.contains { $0.backgroundColor != nil || $0.foregroundColor != nil })
        XCTAssertFalse(saved.runs.contains { $0.underlineStyle != nil })
    }
}
