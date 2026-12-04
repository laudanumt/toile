import XCTest
@testable import ToileCore

final class PatternCardPDFTests: XCTestCase {

    func testPatternCardDrawsOnOnePage() throws {
        var card = PatternCard()
        card.leftFields[0].value = "TT-024"
        card.leftFields[1].value = "Field jacket"
        card.rightFields[0].value = "S–XL"
        card.pieces.rows[0].cells = ["Front", "2", "1½ yd"]
        card.pieces.rows[1].cells = ["Back", "1", "¾ yd"]
        card.notes[1].value = "⅝″ throughout"
        let data = try HandoutPDFExporter.makePDF(title: "Pattern card",
                                                  elements: [.patternCard(PatternCardPDF(card: card))],
                                                  options: .init())
        let document = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        XCTAssertEqual(document.numberOfPages, 1, "the card is one page, like the paper form")
        XCTAssertEqual(document.page(at: 1)?.getBoxRect(.mediaBox).size, CGSize(width: 612, height: 792),
                       "US Letter")
        XCTAssertEqual(PatternCard().pieces.rows.count, 21, "the paper card's 21 piece lines")
        // Kept for a look by eye: open it to see the layout.
        try? data.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("toile-pattern-card.pdf"))
    }

    func testPicturesKeepWhereYouPutThem() throws {
        var card = PatternCard()
        let a = UUID(), b = UUID()
        card.sketches = [a, b]
        // A tall photo (1:2) in a square box, alone: fitted by height, whole, centred.
        let fitted = PatternCard().placement(for: a, in: [a], aspect: 0.5, boxAspect: 1)
        XCTAssertEqual(fitted.y, 0.04, accuracy: 0.001)
        XCTAssertEqual(fitted.width, 0.46, accuracy: 0.001, "0.92 tall at 1:2 is 0.46 wide")
        XCTAssertEqual(fitted.x, 0.27, accuracy: 0.001)
        XCTAssertLessThanOrEqual(fitted.y + fitted.width * 1 / 0.5, 1, "its bottom edge is inside the box")
        card.place(b, at: .init(x: 0.4, y: 0.5, width: 0.3))
        XCTAssertEqual(card.placement(for: b, in: card.sketches, aspect: 1, boxAspect: 1), .init(x: 0.4, y: 0.5, width: 0.3))
        let saved = try XCTUnwrap(PatternCard.decode(XCTUnwrap(card.encoded())))
        XCTAssertEqual(saved.placements?[b.uuidString], .init(x: 0.4, y: 0.5, width: 0.3))
        // Cards saved before placements existed still open.
        let old = #"{"leftFields":[],"rightFields":[],"pieces":{"columns":[],"rows":[],"showsTotal":false},"notes":[],"sketches":[],"swatches":[]}"#
        XCTAssertNotNil(PatternCard.decode(Data(old.utf8)))
    }
}
