import XCTest
import CoreGraphics
import CoreText
@testable import ToileCore

/// Bold used to come out of the exporter as plain text, so what these tests watch is the
/// one step where it was lost: formatted text turning into the CoreText string the PDF
/// renderer draws. Drawing itself is not checked — only that a PDF comes out, that it has
/// the pages it should, and that nothing on the way there throws the formatting away.
final class PDFExportTests: XCTestCase {

    private let styler = PDFTextStyler(lineSpacing: 3)
    private let bodySize: CGFloat = 11

    // MARK: building formatted text

    /// Formatted text written with Foundation's own emphasis attributes, so a test says
    /// exactly what it means instead of leaning on how SwiftUI's opaque Font prints
    /// itself. `RichText.attributed` covers the editor's own representation separately.
    private func emphasised(_ text: String, bold: Bool = false, italic: Bool = false) -> AttributedString {
        var out = AttributedString(text)
        var intent: InlinePresentationIntent = []
        if bold { intent.insert(.stronglyEmphasized) }
        if italic { intent.insert(.emphasized) }
        if !intent.isEmpty { out.inlinePresentationIntent = intent }
        return out
    }

    private func joined(_ parts: [AttributedString]) -> AttributedString {
        var out = AttributedString()
        for part in parts { out.append(part) }
        return out
    }

    // MARK: reading the converted string back

    private func font(at index: Int, in string: NSAttributedString) throws -> CTFont {
        let value = string.attribute(kCTFontAttributeName as NSAttributedString.Key,
                                     at: index, effectiveRange: nil)
        // CTFont bridges as a class, so a conditional cast is a compile error here:
        // unwrap first, then downcast the object.
        let object = try XCTUnwrap(value as AnyObject?, "no font at character \(index)")
        return unsafeDowncast(object, to: CTFont.self)
    }

    private func symbolicTraits(at index: Int, in string: NSAttributedString) throws -> CTFontSymbolicTraits {
        CTFontGetSymbolicTraits(try font(at: index, in: string))
    }

    private func underline(at index: Int, in string: NSAttributedString) -> Int32? {
        let value = string.attribute(kCTUnderlineStyleAttributeName as NSAttributedString.Key,
                                     at: index, effectiveRange: nil)
        return (value as? NSNumber)?.int32Value
    }

    // MARK: unstyled text must not change

    /// The face and size a plain paragraph has always had. If this test fails, every
    /// handout exported before today suddenly looks different.
    func testPlainTextKeepsTheFaceAndSizeItAlwaysHad() throws {
        let words = "Measure the bust at the fullest point."
        let fromPlain = styler.attributed(words, size: bodySize)
        let fromRich = styler.attributed(AttributedString(words), size: bodySize)

        XCTAssertEqual(fromRich.string, words)
        XCTAssertEqual(fromRich.string, fromPlain.string)

        let rich = try font(at: 0, in: fromRich)
        let plain = try font(at: 0, in: fromPlain)
        XCTAssertEqual(CTFontCopyPostScriptName(rich) as String,
                       CTFontCopyPostScriptName(plain) as String,
                       "formatted text with no formatting must draw in the plain face")
        XCTAssertEqual(CTFontCopyPostScriptName(rich) as String, "Helvetica")
        XCTAssertEqual(CTFontGetSize(rich), bodySize, accuracy: 0.001)

        let traits = try symbolicTraits(at: 0, in: fromRich)
        XCTAssertFalse(traits.contains(.traitBold))
        XCTAssertFalse(traits.contains(.traitItalic))
        XCTAssertNil(underline(at: 0, in: fromRich), "nothing asked for an underline")
    }

    // MARK: traits reaching CoreText

    func testABoldRunSurvivesTheConversion() throws {
        let text = joined([emphasised("plain "), emphasised("bold", bold: true)])
        let converted = styler.attributed(text, size: bodySize)

        XCTAssertEqual(converted.string, "plain bold")
        XCTAssertFalse(try symbolicTraits(at: 0, in: converted).contains(.traitBold),
                       "the plain run must stay plain")
        XCTAssertTrue(try symbolicTraits(at: 6, in: converted).contains(.traitBold),
                      "bold in the app must be bold in the PDF")
    }

    func testAnItalicRunSurvivesTheConversion() throws {
        let converted = styler.attributed(emphasised("sloper", italic: true), size: bodySize)
        let traits = try symbolicTraits(at: 0, in: converted)
        XCTAssertTrue(traits.contains(.traitItalic))
        XCTAssertFalse(traits.contains(.traitBold))
    }

    func testBoldItalicGetsBothTraitsAndNotJustOne() throws {
        let converted = styler.attributed(emphasised("ease", bold: true, italic: true), size: bodySize)
        let traits = try symbolicTraits(at: 0, in: converted)
        XCTAssertTrue(traits.contains(.traitBold), "bold-italic lost its bold")
        XCTAssertTrue(traits.contains(.traitItalic), "bold-italic lost its italic")
    }

    func testAnUnderlinedRunSurvivesTheConversion() throws {
        let text = joined([
            RichText.attributed([(text: "under", traits: RichText.Traits(underline: true))]),
            AttributedString("plain")
        ])
        let converted = styler.attributed(text, size: bodySize)

        XCTAssertEqual(converted.string, "underplain")
        XCTAssertEqual(underline(at: 0, in: converted), CTUnderlineStyle.single.rawValue,
                       "the underline must reach CoreText, not stop at the editor")
        XCTAssertNil(underline(at: 5, in: converted), "the underline must not run on")
    }

    /// A run says "bold", never "bold at nine point": the size belongs to the element,
    /// so a heading's runs come out at the heading size from Options.
    func testRunsTakeTheirSizeFromTheElementNotFromThemselves() throws {
        let text = joined([emphasised("Sleeve "), emphasised("draft", bold: true)])
        let converted = styler.attributed(text, size: 20, traits: RichText.Traits(bold: true))

        XCTAssertEqual(CTFontGetSize(try font(at: 0, in: converted)), 20, accuracy: 0.001)
        XCTAssertEqual(CTFontGetSize(try font(at: 7, in: converted)), 20, accuracy: 0.001)
    }

    /// A heading is bold whatever its runs say, and an italic run inside one has to end
    /// up bold *and* italic rather than cancelling the heading's weight.
    func testTheElementsOwnTraitsAreCarriedIntoEveryRun() throws {
        let text = joined([emphasised("Dart "), emphasised("manipulation", italic: true)])
        let converted = styler.attributed(text, size: 14, traits: RichText.Traits(bold: true))

        let plainRun = try symbolicTraits(at: 0, in: converted)
        XCTAssertTrue(plainRun.contains(.traitBold))
        XCTAssertFalse(plainRun.contains(.traitItalic))

        let italicRun = try symbolicTraits(at: 5, in: converted)
        XCTAssertTrue(italicRun.contains(.traitBold), "the heading's weight was dropped")
        XCTAssertTrue(italicRun.contains(.traitItalic))
    }

    func testTextWithNoRunsConvertsToNothingRatherThanCrashing() {
        XCTAssertEqual(styler.attributed(AttributedString(""), size: bodySize).length, 0)
    }

    // MARK: the editor's own representation

    /// The editor writes bold and italic as SwiftUI Font modifiers, and `runs(of:)` reads
    /// them back out of the opaque Font by description. That is the fragile link in the
    /// chain, so it gets its own test: if this one fails, formatting is being lost in
    /// `RichText.runs(of:)` and not in the exporter.
    func testTraitsSurviveTheTripThroughTheEditorsRepresentation() {
        let pieces: [(text: String, traits: RichText.Traits)] = [
            (text: "plain ", traits: RichText.Traits()),
            (text: "bold ", traits: RichText.Traits(bold: true)),
            (text: "italic ", traits: RichText.Traits(italic: true)),
            (text: "both ", traits: RichText.Traits(bold: true, italic: true)),
            (text: "underlined", traits: RichText.Traits(underline: true))
        ]
        let runs = RichText.runs(of: RichText.attributed(pieces))

        XCTAssertEqual(runs.count, pieces.count, "runs were merged or dropped")
        for (actual, expected) in zip(runs, pieces) {
            XCTAssertEqual(actual.0, expected.text)
            XCTAssertEqual(actual.1, expected.traits, "formatting lost for \(expected.text)")
        }
    }

    func testPlainTextConvenienceStillMakesAnUnformattedElement() {
        // A String, not a literal, so this is the same call the app's export makes.
        let words = "Ease at the bust"
        guard case .paragraph(let text) = PDFElement.paragraph(words) else {
            return XCTFail("the String convenience must still make a paragraph")
        }
        XCTAssertEqual(String(text.characters), words)
        XCTAssertTrue(RichText.runs(of: text).allSatisfy { $0.1.isPlain })
    }

    // MARK: the whole export

    private func pageCount(of data: Data) throws -> Int {
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let document = try XCTUnwrap(CGPDFDocument(provider), "the bytes are not a readable PDF")
        return document.numberOfPages
    }

    private var mixedDocument: [PDFElement] {
        let blank = ""
        return [
            .subheading(joined([emphasised("Sleeve "), emphasised("head", italic: true)])),
            .paragraph(joined([
                emphasised("Pin the "),
                emphasised("notch", bold: true),
                emphasised(" to the shoulder seam, then "),
                RichText.attributed([(text: "ease", traits: RichText.Traits(underline: true))]),
                emphasised(" the rest by hand.")
            ])),
            .paragraph(blank),                                // the String convenience
            .table(title: "Measurements (cm)",
                   rows: [PDFTableRow(label: "CIRCUMFERENCE", isHeading: true),
                          PDFTableRow(label: "Bust", value: "92 cm", note: "bust + ease"),
                          PDFTableRow(label: "Waist", value: "74 cm")]),
            .spacer(12),
            .image(Data()),                                   // unreadable: must be skipped
            .paragraph(emphasised("Finish the armhole.", bold: true, italic: true))
        ]
    }

    func testMakePDFReturnsRealPDFBytesForMixedFormatting() throws {
        var options = HandoutPDFExporter.Options()
        options.footerText = "Sleeve draft"

        let data = try HandoutPDFExporter.makePDF(title: "Sleeve draft",
                                                  elements: mixedDocument,
                                                  options: options)

        XCTAssertFalse(data.isEmpty)
        XCTAssertEqual(Data(data.prefix(4)), Data("%PDF".utf8), "that is not a PDF")
        XCTAssertEqual(try pageCount(of: data), 1)
    }

    func testAnEmptyDocumentStillProducesOnePage() throws {
        let data = try HandoutPDFExporter.makePDF(title: "", elements: [])
        XCTAssertEqual(Data(data.prefix(4)), Data("%PDF".utf8))
        XCTAssertEqual(try pageCount(of: data), 1)
    }

    func testAPageBreakStartsANewPage() throws {
        let data = try HandoutPDFExporter.makePDF(
            title: "Sleeve draft",
            elements: [.paragraph(emphasised("Front", bold: true)),
                       .pageBreak,
                       .paragraph(emphasised("Back", italic: true))])
        XCTAssertEqual(try pageCount(of: data), 2)
    }

    /// The part most likely to break: one paragraph of many runs, longer than a page, so
    /// the renderer has to cut it and carry the rest — with its formatting — onto the next.
    func testALongFormattedParagraphFlowsOntoMorePages() throws {
        let parts = (0..<300).map {
            emphasised("Pin the sleeve head at notch \($0). ", bold: $0.isMultiple(of: 2))
        }
        let data = try HandoutPDFExporter.makePDF(title: "Sleeve draft",
                                                  elements: [.paragraph(joined(parts))])

        XCTAssertGreaterThan(try pageCount(of: data), 1,
                             "a paragraph longer than a page must flow onto the next one")
    }

    /// A4 and a footer change where the text may go; pagination has to follow.
    func testOptionsStillChangeThePageItFillsUp() throws {
        var options = HandoutPDFExporter.Options()
        options.pageSize = .a4
        options.footerText = "Toile"
        options.bodyFontSize = 9
        options.margin = 72

        // Enough text to overrun an A4 page at 9 point inside one-inch margins.
        let parts = (0..<1200).map { emphasised("Notch \($0). ", bold: $0.isMultiple(of: 3)) }
        let data = try HandoutPDFExporter.makePDF(title: "Sleeve draft",
                                                  elements: [.paragraph(joined(parts))],
                                                  options: options)

        XCTAssertEqual(Data(data.prefix(4)), Data("%PDF".utf8))
        XCTAssertGreaterThan(try pageCount(of: data), 1)
    }
}

// MARK: - the storage round trip

extension PDFExportTests {

    /// The path that actually matters: type it, save it, open it again, export it.
    /// If the traits do not survive JSON, nothing downstream can recover them.
    func testBoldItalicSurvivesEncodeAndDecode() throws {
        let original = RichText.attributed([
            (text: "plain ", traits: .init()),
            (text: "bold-italic", traits: .init(bold: true, italic: true)),
            (text: " underlined", traits: .init(underline: true))
        ])
        let data = try XCTUnwrap(RichText.encode(original), "nothing encoded")
        let reopened = try XCTUnwrap(RichText.decode(data), "nothing decoded")

        let traits = RichText.runs(of: reopened).map(\.1)
        XCTAssertEqual(traits, [
            RichText.Traits(),
            RichText.Traits(bold: true, italic: true),
            RichText.Traits(underline: true)
        ], "formatting lost on the way through storage")
    }
}
