import XCTest
@testable import ToileCore

/// The sleeve-draft template is a transcription of a real Week 6 lecture sheet.
/// These assertions are the numbers written on that page: if the engine ever stops
/// reproducing them, the template is wrong and this test says so.
final class SleeveDraftTemplateTests: XCTestCase {

    private var sheet: MeasurementSheet { MeasurementTemplates.sleeveDraft.sheet }

    private func inches(_ solution: SheetSolution, _ key: String) -> Double {
        (solution.values[key]?.n ?? .nan) / millimetresPerInch
    }

    func testTheTemplateSolvesWithNoErrors() {
        let solution = sheet.solve()
        XCTAssertTrue(solution.errors.isEmpty, "\(solution.errors)")
    }

    func testItIsWrittenInInches() {
        XCTAssertEqual(sheet.workingUnit, .inch)
        XCTAssertEqual(sheet.displayUnit, .inch)
        XCTAssertEqual(sheet.precision, .eighth)
    }

    /// Step 4: cap height is the two armhole measurements added and divided by three.
    func testCapHeightMatchesTheHandout() {
        let s = sheet.solve()
        XCTAssertEqual(inches(s, "ah_total"), 21.125, accuracy: 1e-9, "10 1/8 + 11")
        XCTAssertEqual(inches(s, "cap_height"), 21.125 / 3, accuracy: 1e-9, "written as approx 7")
    }

    /// Steps 6 and 7: each cap length is its armhole measurement less the ease.
    func testCapLengthsMatchTheHandout() {
        let s = sheet.solve()
        XCTAssertEqual(inches(s, "back_cap"), 10.625, accuracy: 1e-9, "11 - 3/8 = 10 5/8")
        XCTAssertEqual(inches(s, "front_cap"), 9.75, accuracy: 1e-9, "10 1/8 - 3/8 = 9 3/4")
    }

    /// The page writes fractions, so the app has to as well.
    func testValuesDisplayAsFractionsNotDecimals() {
        let s = sheet.solve()
        XCTAssertEqual(sheet.displayText(for: "back_cap", in: s), "10\u{215D}\"")
        XCTAssertEqual(sheet.displayText(for: "front_cap", in: s), "9\u{00BE}\"")
    }

    /// Step 18: the hem splits between top and under sleeve.
    func testSleeveSplitMatchesTheHandout() {
        let s = sheet.solve()
        XCTAssertEqual(inches(s, "top_sleeve"), 6.5, accuracy: 1e-9, "65% of 10")
        XCTAssertEqual(inches(s, "under_sleeve"), 3.5, accuracy: 1e-9, "the remainder")
    }

    /// The whole point of the ease being its own row: change it once, both caps follow.
    func testChangingTheEaseUpdatesBothCapLengths() {
        var s = sheet
        guard let index = s.rows.firstIndex(where: { $0.key == "ease" }) else {
            return XCTFail("the template should have an ease row")
        }
        s.rows[index].inputValue = 0.25 * millimetresPerInch   // the "more ease" option
        let solved = s.solve()
        XCTAssertEqual(inches(solved, "back_cap"), 10.75, accuracy: 1e-9)
        XCTAssertEqual(inches(solved, "front_cap"), 9.875, accuracy: 1e-9)
        XCTAssertEqual(s.displayText(for: "back_cap", in: solved), "10\u{00BE}\"")
    }

    /// Changing one armhole measurement must ripple into the cap height too.
    func testChangingAnArmholeMeasurementRipples() {
        var s = sheet
        guard let index = s.rows.firstIndex(where: { $0.key == "ah_front" }) else {
            return XCTFail("the template should have an AH Front row")
        }
        s.rows[index].inputValue = 11 * millimetresPerInch
        let solved = s.solve()
        XCTAssertEqual(inches(solved, "ah_total"), 22, accuracy: 1e-9)
        XCTAssertEqual(inches(solved, "cap_height"), 22.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(inches(solved, "front_cap"), 10.625, accuracy: 1e-9)
    }

    /// Row labels have to make sense to someone who has not just read the handout.
    func testRowLabelsSpellOutTheAbbreviation() {
        let labels = sheet.rows.map(\.label)
        XCTAssertTrue(labels.contains { $0.lowercased().contains("front armhole") },
                      "AH Front should say armhole, not just AH: \(labels)")
        XCTAssertTrue(labels.contains { $0.lowercased().contains("back armhole") },
                      "AH Back should say armhole, not just AH: \(labels)")
        for label in labels {
            XCTAssertFalse(label == "AH Front" || label == "AH Back" || label == "AH total",
                           "bare abbreviation left in a label: \(label)")
        }
    }

    func testEveryRowCarriesItsStepNote() {
        let derived = sheet.rows.filter { !$0.isInput }
        XCTAssertFalse(derived.isEmpty)
        for row in derived {
            XCTAssertNotNil(row.note, "\(row.label) should say which step it came from")
        }
    }
}
