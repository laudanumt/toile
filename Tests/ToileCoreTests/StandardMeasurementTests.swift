import XCTest
@testable import ToileCore

/// The point of standard measurements: a client sheet filled in once feeds every
/// draft in the project, whatever each form happens to call the measurement.
final class StandardMeasurementTests: XCTestCase {

    private func inches(_ v: Double) -> Double { v * millimetresPerInch }

    func testDifferentSpellingsResolveToOneMeasurement() {
        for spelling in ["AH Front", "ah_front", "Armscye to armscye front", "front armhole", "Front Armhole"] {
            XCTAssertEqual(StandardMeasurements.find(spelling)?.id, "front_armhole", "failed on \(spelling)")
        }
        for spelling in ["AH Back", "Armscye to armscye back", "back armhole"] {
            XCTAssertEqual(StandardMeasurements.find(spelling)?.id, "back_armhole", "failed on \(spelling)")
        }
        XCTAssertNil(StandardMeasurements.find("something nobody measures"))
    }

    func testRowsPickUpTheirStandardFromTheirLabel() {
        XCTAssertEqual(SheetRow(key: "x", label: "Front armhole").standardID, "front_armhole")
        XCTAssertEqual(SheetRow(key: "ah_front", label: "AH Front").standardID, "front_armhole")
        XCTAssertEqual(SheetRow(key: "total_bust", label: "Total bust").standardID, "total_bust")
        XCTAssertNil(SheetRow(key: "row_1", label: "Row 1").standardID)
    }

    func testTheTwoFormsAndTheSleeveDraftAgreeOnTheArmholes() {
        let sleeve = MeasurementTemplates.sleeveDraft.sheet
        let mens = MeasurementTemplates.mensModel.sheet
        let womens = MeasurementTemplates.womensModel.sheet

        func standard(_ sheet: MeasurementSheet, _ key: String) -> String? {
            sheet.rows.first { $0.key == key }?.standardID
        }
        XCTAssertEqual(standard(sleeve, "ah_front"), "front_armhole")
        XCTAssertEqual(standard(mens, "armscye_front"), "front_armhole")
        XCTAssertEqual(standard(womens, "armscye_front"), "front_armhole")
        XCTAssertEqual(standard(sleeve, "ah_back"), "back_armhole")
        XCTAssertEqual(standard(mens, "armscye_back"), "back_armhole")
    }

    /// The whole feature in one test: fill in the client's form, start a sleeve,
    /// and the sleeve already knows the armholes.
    func testASleeveDraftInheritsTheClientsMeasurements() {
        var client = MeasurementTemplates.mensModel.sheet
        for (key, value) in [("armscye_front", 10.25), ("armscye_back", 10.375)] {
            if let i = client.rows.firstIndex(where: { $0.key == key }) {
                client.rows[i].inputValue = inches(value)
            }
        }
        let shared = [MeasurementSheet.Shared(name: "Drew Kenney", sheet: client)]
        let external = MeasurementSheet.externalValues(from: shared)
        let sources = MeasurementSheet.externalSources(from: shared)

        // A fresh sleeve draft: nothing typed into its armhole rows.
        var sleeve = MeasurementTemplates.sleeveDraft.sheet
        for key in ["ah_front", "ah_back"] {
            if let i = sleeve.rows.firstIndex(where: { $0.key == key }) {
                sleeve.rows[i].inputValue = nil
            }
        }

        let solution = sleeve.solve(external: external, sources: sources)
        XCTAssertEqual(solution.values["ah_front"]!.n, inches(10.25), accuracy: 1e-9)
        XCTAssertEqual(solution.values["ah_back"]!.n, inches(10.375), accuracy: 1e-9)
        XCTAssertEqual(solution.inherited["ah_front"], "Drew Kenney")

        // And the derived rows follow from them.
        XCTAssertEqual(solution.values["ah_total"]!.n, inches(20.625), accuracy: 1e-6)
        XCTAssertEqual(sleeve.displayText(for: "back_cap", in: solution), "10\"")
    }

    /// Typing a number here overrides the project's: the local sheet always wins.
    func testATypedValueBeatsAnInheritedOne() {
        var client = MeasurementTemplates.mensModel.sheet
        if let i = client.rows.firstIndex(where: { $0.key == "armscye_front" }) {
            client.rows[i].inputValue = inches(10.25)
        }
        let shared = [MeasurementSheet.Shared(name: "Drew Kenney", sheet: client)]

        var sleeve = MeasurementTemplates.sleeveDraft.sheet
        if let i = sleeve.rows.firstIndex(where: { $0.key == "ah_front" }) {
            sleeve.rows[i].inputValue = inches(12)
        }
        let solution = sleeve.solve(external: MeasurementSheet.externalValues(from: shared),
                                    sources: MeasurementSheet.externalSources(from: shared))
        XCTAssertEqual(solution.values["ah_front"]!.n, inches(12), accuracy: 1e-9)
        XCTAssertNil(solution.inherited["ah_front"], "a typed value is not inherited")
    }

    /// With no project sheet, an empty row is still simply unmeasured.
    func testNothingIsInventedWhenTheProjectHasNoSheets() {
        var sleeve = MeasurementTemplates.sleeveDraft.sheet
        if let i = sleeve.rows.firstIndex(where: { $0.key == "ah_front" }) {
            sleeve.rows[i].inputValue = nil
        }
        let solution = sleeve.solve()
        XCTAssertNil(solution.values["ah_front"])
        XCTAssertTrue(sleeve.isAwaiting("ah_front", in: solution))
    }

    func testAFormulaCanNameAStandardMeasurementDirectly() {
        var client = MeasurementTemplates.womensModel.sheet
        if let i = client.rows.firstIndex(where: { $0.key == "total_bust" }) {
            client.rows[i].inputValue = inches(36)
        }
        let external = MeasurementSheet.externalValues(
            from: [.init(name: "Client", sheet: client)])

        let draft = MeasurementSheet(rows: [
            SheetRow(key: "quarter", label: "Quarter bust", formula: "[Bust] / 4")
        ], workingUnit: .inch, displayUnit: .inch)
        let solution = draft.solve(external: external)
        XCTAssertTrue(solution.errors.isEmpty, "\(solution.errors)")
        XCTAssertEqual(solution.values["quarter"]!.n, inches(9), accuracy: 1e-9)
    }
}

// MARK: - the shorthand a pattern cutter actually writes

extension StandardMeasurementTests {

    func testAbbreviationsExpandWholeWordsOnly() {
        XCTAssertEqual(StandardMeasurements.expand("CB to waist"), "center back to waist")
        XCTAssertEqual(StandardMeasurements.expand("CF length"), "center front length")
        XCTAssertEqual(StandardMeasurements.expand("LPS to BP"), "low point shoulder to bust point")
        XCTAssertEqual(StandardMeasurements.expand("HPS"), "high point shoulder")
        // CBN is its own thing, not CB followed by a stray N.
        XCTAssertEqual(StandardMeasurements.expand("CBN to waist"), "center back neck to waist")
        // A word that merely contains the letters is left alone.
        XCTAssertEqual(StandardMeasurements.expand("scab"), "scab")
    }

    func testWrittenOutNamesFindTheAbbreviatedRow() {
        XCTAssertEqual(StandardMeasurements.find("center back neck to waist")?.id, "cbn_to_waist")
        XCTAssertEqual(StandardMeasurements.find("CBN to waist")?.id, "cbn_to_waist")
        XCTAssertEqual(StandardMeasurements.find("low point shoulder to BP")?.id, "lps_to_bp")
    }

    func testSearchWorksFromEitherSpelling() {
        let short = StandardMeasurements.search("LPS").map(\.id)
        XCTAssertTrue(short.contains("lps_to_bp"), "searching the abbreviation should find it")
        let long = StandardMeasurements.search("low point shoulder").map(\.id)
        XCTAssertTrue(long.contains("lps_to_bp"), "searching the words should find the same row")
        XCTAssertTrue(StandardMeasurements.search("center front").map(\.id).contains("cfn_to_waist"))
    }

    func testEmptySearchReturnsTheWholeCatalogue() {
        XCTAssertEqual(StandardMeasurements.search("  ").count, StandardMeasurements.all.count)
    }
}
