import XCTest
import CoreGraphics
@testable import ToileCore

final class CroquisTests: XCTestCase {

    func testEveryLandmarkSitsInsideTheDrawing() {
        let points: [(String, CGPoint)] = [
            ("hpsLeft", Croquis.hpsLeft), ("hpsRight", Croquis.hpsRight),
            ("lpsLeft", Croquis.lpsLeft), ("lpsRight", Croquis.lpsRight),
            ("cfn", Croquis.cfn), ("cbn", Croquis.cbn),
            ("bustLeft", Croquis.bustLeft), ("waistRight", Croquis.waistRight),
            ("elbowRight", Croquis.elbowRight), ("wristRight", Croquis.wristRight),
            ("ankleRight", Croquis.ankleRight)
        ]
        for (name, p) in points {
            XCTAssertTrue((0...1).contains(p.x), "\(name) x out of range: \(p.x)")
            XCTAssertTrue((0...1).contains(p.y), "\(name) y out of range: \(p.y)")
        }
    }

    /// Anatomy has an order to it, and getting it wrong would be obvious on screen.
    func testLevelsRunDownTheBodyInOrder() {
        let levels: [(String, CGFloat)] = [
            ("chin", Croquis.chin), ("neckBase", Croquis.neckBase),
            ("shoulder", Croquis.shoulder), ("bust", Croquis.bustLevel),
            ("underBust", Croquis.underBust), ("waist", Croquis.waist),
            ("highHip", Croquis.highHip), ("hip", Croquis.hip),
            ("crotch", Croquis.crotch), ("knee", Croquis.knee),
            ("ankle", Croquis.ankle), ("floor", Croquis.floor)
        ]
        for (a, b) in zip(levels, levels.dropFirst()) {
            XCTAssertLessThan(a.1, b.1, "\(a.0) should sit above \(b.0)")
        }
    }

    /// HPS is at the neck, LPS at the shoulder tip: HPS must be the inner one.
    func testHPSIsInsideLPSAndSlightlyHigher() {
        XCTAssertGreaterThan(Croquis.hpsLeft.x, Croquis.lpsLeft.x)
        XCTAssertLessThan(Croquis.hpsRight.x, Croquis.lpsRight.x)
        XCTAssertLessThan(Croquis.hpsLeft.y, Croquis.lpsLeft.y, "the shoulder slopes down from the neck")
    }

    func testTheNapeSitsBehindAndAboveTheFrontNeck() {
        XCTAssertLessThan(Croquis.cbn.y, Croquis.cfn.y)
        XCTAssertEqual(Croquis.cbn.x, Croquis.centre, accuracy: 0.0001)
        XCTAssertEqual(Croquis.cfn.x, Croquis.centre, accuracy: 0.0001)
    }

    func testTheFigureKnowsWhereTheFormsMeasurementsGo() {
        let forms = MeasurementTemplates.womensModel.sheet.rows
            + MeasurementTemplates.mensModel.sheet.rows
        var unknown: [String] = []
        for row in forms {
            guard let id = row.standardID else {
                unknown.append(row.label)
                continue
            }
            if !Croquis.canShow(id) { unknown.append(row.label) }
        }
        XCTAssertTrue(unknown.isEmpty, "the figure cannot place: \(unknown)")
    }

    func testBackMeasurementsAreMarkedAsSuch() {
        XCTAssertTrue(Croquis.behindTheBody.contains("cbn_to_floor"))
        XCTAssertFalse(Croquis.behindTheBody.contains("cfn_to_floor"))
    }

    /// An unknown measurement draws nothing rather than something invented.
    func testUnknownMeasurementsDrawNothing() {
        XCTAssertTrue(Croquis.marks(for: "not_a_measurement").isEmpty)
        XCTAssertFalse(Croquis.canShow("not_a_measurement"))
    }

    func testGirthsAreSymmetricalAboutTheCentre() {
        for id in ["total_bust", "total_waist", "total_hip"] {
            guard case .girth(_, let halfWidth)? = Croquis.marks(for: id).first else {
                return XCTFail("\(id) should be a girth")
            }
            XCTAssertGreaterThan(halfWidth, 0)
        }
    }
}
