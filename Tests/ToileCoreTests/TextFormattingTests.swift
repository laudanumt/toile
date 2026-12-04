import XCTest
import SwiftUI
@testable import ToileCore

final class TextFormattingTests: XCTestCase {

    private func plain(_ t: AttributedString) -> String { String(t.characters) }

    func testBulletsGoOnAndComeOff() {
        var t = AttributedString("one\ntwo")
        TextFormatting.apply(.list(.bulleted), from: 0, to: 7, in: &t)
        XCTAssertEqual(plain(t), "• one\n• two")
        TextFormatting.apply(.list(.bulleted), from: 0, to: plain(t).count, in: &t)
        XCTAssertEqual(plain(t), "one\ntwo")
    }

    func testNumberedListAndReturn() {
        var t = AttributedString("cut\nsew")
        TextFormatting.apply(.list(.numbered), from: 0, to: 7, in: &t)
        XCTAssertEqual(plain(t), "1. cut\n2. sew")
        // Return after "2. sew" gives "3. ".
        t.append(AttributedString("\n"))
        let cursor = TextFormatting.continueLine(afterNewlineAt: plain(t).count - 1, in: &t)
        XCTAssertEqual(plain(t), "1. cut\n2. sew\n3. ")
        XCTAssertEqual(cursor, plain(t).count)
        // Return on the empty item ends the list.
        t.append(AttributedString("\n"))
        let end = TextFormatting.continueLine(afterNewlineAt: plain(t).count - 1, in: &t)
        XCTAssertEqual(plain(t), "1. cut\n2. sew\n")
        XCTAssertEqual(end, plain(t).count)
    }

    func testIndentAndQuote() {
        var t = AttributedString("– note")
        TextFormatting.apply(.indent, from: 2, to: 2, in: &t)
        XCTAssertEqual(plain(t), "\t– note")
        TextFormatting.apply(.quote, from: 2, to: 2, in: &t)
        XCTAssertEqual(plain(t), "\t▎ – note")
        let p = TextFormatting.prefix(of: plain(t))
        XCTAssertEqual(p.indent, 1); XCTAssertTrue(p.quote); XCTAssertEqual(p.list, .dashed)
        TextFormatting.apply(.outdent, from: 0, to: 0, in: &t)
        TextFormatting.apply(.quote, from: 0, to: 0, in: &t)
        XCTAssertEqual(plain(t), "– note")
    }

    func testKeysSurviveSavingAndTheCalculator() {
        var t = AttributedString("Title\nbody")
        TextFormatting.setParagraph(.heading, from: 0, to: 0, in: &t)
        let r = t.range(of: "body")!
        t[r].toileHighlight = TextPalette.pink.rawValue
        t[r].toileColour = TextPalette.blue.rawValue

        let stripped = PlainCalc.stripStyling(t)
        let back = RichText.decode(RichText.encode(stripped)!)!
        let runs = RichText.runs(of: back)
        XCTAssertEqual(runs.first?.1.paragraph, .heading)
        XCTAssertEqual(runs.last?.1.highlight, .pink)
        XCTAssertEqual(runs.last?.1.colour, .blue)
    }

    func testOldTextStillReads() {
        // Saved with the plain SwiftUI scope, before Toile's keys existed.
        struct Old: Codable { @CodableConfiguration(from: \.swiftUI) var text = AttributedString() }
        var old = Old(); old.text = AttributedString("hello")
        let data = try! JSONEncoder().encode(old)
        XCTAssertEqual(RichText.decode(data).map { String($0.characters) }, "hello")
    }

    func testCalculatorReadsThroughListMarkers() {
        let sheet = MeasurementSheet(rows: [
            SheetRow(key: "back_armhole", label: "Back armhole", inputValue: 10 * 25.4)
        ], displayUnit: .inch, precision: .eighth)
        let calc = PlainCalc.forPage(sheets: [sheet])
        XCTAssertEqual(calc.answer(for: "• back armhole / 4 ="), "2½\"")
        XCTAssertEqual(calc.answer(for: "\t– back armhole / 4 ="), "2½\"")
        XCTAssertEqual(calc.answer(for: "▎ back armhole / 4 ="), "2½\"")
    }
}
