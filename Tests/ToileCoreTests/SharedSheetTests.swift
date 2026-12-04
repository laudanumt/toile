import XCTest
@testable import ToileCore

/// One handout records the model's measurements; another builds a draft from them.
final class SharedSheetTests: XCTestCase {

    private func inches(_ v: Double) -> Double { v * millimetresPerInch }

    private var modelSheet: MeasurementSheet {
        var sheet = MeasurementTemplates.mensModel.sheet
        for (key, value) in [("total_chest", 39.5), ("armscye_front", 10.25), ("armscye_back", 10.375)] {
            if let i = sheet.rows.firstIndex(where: { $0.key == key }) {
                sheet.rows[i].inputValue = inches(value)
            }
        }
        return sheet
    }

    private var shared: [MeasurementSheet.Shared] {
        [.init(name: "Drew Kenney", sheet: modelSheet)]
    }

    func testAFormulaCanReadAnotherSheetsRow() {
        let external = MeasurementSheet.externalValues(from: shared)
        let draft = MeasurementSheet(rows: [
            SheetRow(key: "half_chest", label: "Half chest", formula: "[Total chest] / 2")
        ], workingUnit: .inch, displayUnit: .inch)

        let solution = draft.solve(external: external)
        XCTAssertTrue(solution.errors.isEmpty, "\(solution.errors)")
        XCTAssertEqual(solution.values["half_chest"]!.n, inches(19.75), accuracy: 1e-9)
    }

    func testQualifiedNamesWork() {
        let external = MeasurementSheet.externalValues(from: shared)
        let draft = MeasurementSheet(rows: [
            SheetRow(key: "cap", label: "Cap height",
                     formula: "([Drew Kenney: Armscye to armscye front] + [Drew Kenney: Armscye to armscye back]) / 3")
        ], workingUnit: .inch, displayUnit: .inch)

        let solution = draft.solve(external: external)
        XCTAssertTrue(solution.errors.isEmpty, "\(solution.errors)")
        XCTAssertEqual(solution.values["cap"]!.n, inches(20.625) / 3, accuracy: 1e-6)
    }

    /// A local row of the same name wins, so a sheet is never quietly hijacked.
    func testALocalRowTakesPrecedenceOverAPublishedOne() {
        let external = MeasurementSheet.externalValues(from: shared)
        let draft = MeasurementSheet(rows: [
            SheetRow(key: "total_chest", label: "Total chest", inputValue: inches(44)),
            SheetRow(key: "half", label: "Half", formula: "[Total chest] / 2")
        ], workingUnit: .inch, displayUnit: .inch)

        XCTAssertEqual(draft.solve(external: external).values["half"]!.n, inches(22), accuracy: 1e-9)
    }

    func testAnUnknownNameIsStillAnError() {
        let draft = MeasurementSheet(rows: [
            SheetRow(key: "x", label: "X", formula: "[Total chest] / 2")
        ], workingUnit: .inch, displayUnit: .inch)
        XCTAssertNotNil(draft.solve().errors["x"], "without the shared sheet this cannot resolve")
    }

    /// Rows nobody has measured publish nothing, rather than publishing zero.
    func testUnmeasuredRowsArePublishedAsNothing() {
        let external = MeasurementSheet.externalValues(from: shared)
        XCTAssertNil(external["inseam (from crotch to floor)"], "blank rows must not become 0")
        XCTAssertNotNil(external["total chest"])
    }

    func testReferenceNamesAreOfferedForInsertion() {
        let names = MeasurementSheet.referenceNames(from: shared)
        XCTAssertTrue(names.contains { $0.insert == "[Drew Kenney: Total chest]" })
        XCTAssertTrue(names.contains { $0.display == "Drew Kenney → Total chest" })
    }
}
