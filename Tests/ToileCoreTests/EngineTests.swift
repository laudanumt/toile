import XCTest
@testable import ToileCore

/// These mirror a reference implementation that was run and verified before the port.
/// Every expected number here was produced by that reference, not by hand.
final class EngineTests: XCTestCase {

    private let chest = Value.length(960)   // 96 cm

    private func ev(_ source: String,
                    _ vars: [String: Value] = [:],
                    unit: LengthUnit = .cm) throws -> Value {
        try Evaluator.evaluate(Parser.parse(source),
                               workingUnitMillimetres: unit.millimetres,
                               resolve: { vars[$0] })
    }

    private func assertThrows(_ source: String, _ vars: [String: Value] = [:],
                              _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try ev(source, vars), message, file: file, line: line)
    }

    // MARK: bare numbers: scalars when multiplying, measurements when adding

    func testUnitCoercionInAddition() throws {
        let v = try ev("chest/8 + 10.5", ["chest": chest])
        XCTAssertEqual(v.n, 225.0, accuracy: 1e-9)
        XCTAssertEqual(v.kind, .length)
    }

    func testUnitCoercionInSubtraction() throws {
        XCTAssertEqual(try ev("chest/4 - 1.5", ["chest": chest]).n, 225.0, accuracy: 1e-9)
    }

    func testDivisionAndMultiplicationTreatBareNumbersAsScalars() throws {
        XCTAssertEqual(try ev("chest/2", ["chest": chest]).n, 480.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("2*chest", ["chest": chest]).n, 1920.0, accuracy: 1e-9)
    }

    func testPlainArithmeticStaysPlain() throws {
        let v = try ev("3 + 4*2")
        XCTAssertEqual(v.n, 11.0, accuracy: 1e-9)
        XCTAssertEqual(v.kind, .scalar)
    }

    // MARK: dimensional rules

    func testLengthDividedByLengthIsAScalar() throws {
        let v = try ev("chest/chest", ["chest": chest])
        XCTAssertEqual(v.kind, .scalar)
        XCTAssertEqual(v.n, 1.0, accuracy: 1e-9)
    }

    func testNonsenseIsRefused() {
        assertThrows("chest*chest", ["chest": chest], "two lengths multiplied is an area")
        assertThrows("8/chest", ["chest": chest], "a number over a length is meaningless here")
        assertThrows("chest^2", ["chest": chest], "powers of measurements")
        assertThrows("10cm / 0", [:], "division by zero")
        assertThrows("sqrt(chest)", ["chest": chest], "sqrt of a measurement")
        assertThrows("frobnicate(2)", [:], "unknown function")
    }

    // MARK: units

    func testExplicitUnits() throws {
        XCTAssertEqual(try ev("96cm").n, 960.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("2in").n, 50.8, accuracy: 1e-9)
        XCTAssertEqual(try ev("2\"").n, 50.8, accuracy: 1e-9)
        XCTAssertEqual(try ev("5mm").n, 5.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("1m").n, 1000.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("10cm + 1in").n, 125.4, accuracy: 1e-9)
    }

    func testWorkingUnitChangesWhatABareNumberMeans() throws {
        XCTAssertEqual(try ev("chest/8 + 1", ["chest": chest], unit: .inch).n, 145.4, accuracy: 1e-9)
        XCTAssertEqual(try ev("chest/8 + 1", ["chest": chest], unit: .cm).n, 130.0, accuracy: 1e-9)
    }

    // MARK: fraction literals

    func testFractionLiterals() throws {
        XCTAssertEqual(try ev("1 1/2\"").n, 38.1, accuracy: 1e-9)
        XCTAssertEqual(try ev("1-1/2\"").n, 38.1, accuracy: 1e-9)
        XCTAssertEqual(try ev("3/8\"").n, 9.525, accuracy: 1e-9)
        XCTAssertEqual(try ev("1/2\"").n, 12.7, accuracy: 1e-9)
        XCTAssertEqual(try ev("1/4in").n, 6.35, accuracy: 1e-9)
        let bare = try ev("1 1/2")
        XCTAssertEqual(bare.n, 1.5, accuracy: 1e-9)
        XCTAssertEqual(bare.kind, .scalar)
    }

    /// The case that broke the first tokenizer: a fraction must not swallow a minus sign.
    func testSubtractionIsNotMistakenForAMixedFraction() throws {
        let v = try ev("bust/2 - 1/4in", ["bust": .length(1000)])
        XCTAssertEqual(v.n, 493.65, accuracy: 1e-9)
    }

    func testDivisionIsNotMistakenForAFraction() throws {
        XCTAssertEqual(try ev("96 / 8").n, 12.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("chest/8", ["chest": chest]).n, 120.0, accuracy: 1e-9)
    }

    /// A unit name must not eat the start of a function name: "2*min(4,9)" is not "2 m".
    func testUnitDoesNotSwallowAnIdentifier() throws {
        XCTAssertEqual(try ev("2*min(4,9)").n, 8.0, accuracy: 1e-9)
    }

    // MARK: functions

    func testRoundingToFractionsOfAnInch() throws {
        XCTAssertEqual(try ev("round8(10.1cm)").n, 101.6, accuracy: 1e-9)
        XCTAssertEqual(try ev("round16(1.03in)").n, 25.4, accuracy: 1e-9)
        let ticks = try ev("round8(10.1cm)").n / millimetresPerInch * 8
        XCTAssertEqual(ticks, ticks.rounded(), accuracy: 1e-9, "result must sit on an eighth")
    }

    func testConditionals() throws {
        XCTAssertEqual(try ev("if(chest > 90cm, 10cm, 20cm)", ["chest": chest]).n, 100.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("if(chest < 90cm, 10cm, 20cm)", ["chest": chest]).n, 200.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("if(chest>100cm, 1cm, if(chest>90cm, 2cm, 3cm))", ["chest": chest]).n,
                       20.0, accuracy: 1e-9)
    }

    func testOtherFunctions() throws {
        XCTAssertEqual(try ev("min(chest, 100)", ["chest": chest]).n, 960.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("max(2cm, 3cm)").n, 30.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("abs(0cm - 5cm)").n, 50.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("round(10.37cm, 1)").n, 104.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("floor(10.9cm)").n, 100.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("sqrt(16)").n, 4.0, accuracy: 1e-9)
    }

    // MARK: precedence

    func testPrecedenceAndAssociativity() throws {
        XCTAssertEqual(try ev("2 + 3 * 4").n, 14.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("(2 + 3) * 4").n, 20.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("0cm - -5cm").n, 50.0, accuracy: 1e-9)
        XCTAssertEqual(try ev("2^3^2").n, 512.0, accuracy: 1e-9, "^ is right-associative")
        XCTAssertEqual(try ev("3 > 2").kind, .boolean)
    }

    func testMalformedFormulasAreRefusedNotGuessed() {
        for bad in ["chest +", "(2 + 3", "2 + + ", "foo(", "chest $ 2", "[unclosed"] {
            XCTAssertThrowsError(try Parser.parse(bad), "should refuse \(bad)")
        }
    }

    // MARK: formatting

    func testFractionalInchFormatting() {
        XCTAssertEqual(ToileFormatter.inches(38.1), "1\u{00BD}\"")
        XCTAssertEqual(ToileFormatter.inches(9.525), "\u{215C}\"")
        XCTAssertEqual(ToileFormatter.inches(25.4), "1\"")
        XCTAssertEqual(ToileFormatter.inches(0), "0\"")
        XCTAssertEqual(ToileFormatter.inches(26.0), "1\"", "snaps to the nearest eighth")
        XCTAssertEqual(ToileFormatter.inches(-38.1), "-1\u{00BD}\"")
        XCTAssertEqual(ToileFormatter.inches(millimetresPerInch/16, precision: .sixteenth), "1/16\"")
        XCTAssertEqual(ToileFormatter.inches(38.1, precision: .eighth, useVulgarFractions: false), "1 1/2\"")
    }

    func testMetricFormatting() {
        XCTAssertEqual(ToileFormatter.metric(225, unit: .cm), "22.5 cm")
        XCTAssertEqual(ToileFormatter.metric(200, unit: .cm), "20 cm")
    }

    func testTypedInputIsParsed() {
        XCTAssertEqual(ToileFormatter.parseInput("22.5", unit: .cm)!, 225.0, accuracy: 1e-9)
        XCTAssertEqual(ToileFormatter.parseInput("1 1/2", unit: .inch)!, 38.1, accuracy: 1e-9)
        XCTAssertEqual(ToileFormatter.parseInput("96cm", unit: .inch)!, 960.0, accuracy: 1e-9)
        XCTAssertNil(ToileFormatter.parseInput("", unit: .cm))
    }
}
