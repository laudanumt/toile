import XCTest
@testable import ToileCore

/// The file-reading half of WordImporter is macOS-only and needs a real .docx, so what
/// is tested here is the part that can actually be wrong: deciding what each paragraph
/// becomes. Expected results were verified against a reference run before porting.
final class WordImportTests: XCTestCase {

    private typealias P = WordImporter.ParagraphStyleInfo

    /// A handout shaped like a real one: a title, two subheadings, body text,
    /// bold labels, a bold full sentence, and a bulleted list.
    private let handout: [WordImporter.ParagraphStyleInfo] = [
        P(text: "Bodice Block Draft", pointSize: 24, isBold: true),
        P(text: "", pointSize: 12, isBold: false),
        P(text: "Taking the measurements", pointSize: 14, isBold: true),
        P(text: "Measure the bust at the fullest point, keeping the tape level around the back. Record to the nearest half centimetre, and keep one finger under the tape.", pointSize: 12, isBold: false),
        P(text: "Bust", pointSize: 12, isBold: true),
        P(text: "Waist", pointSize: 12, isBold: true),
        P(text: "Add 6 cm of ease across the bust before dividing.", pointSize: 12, isBold: false),
        P(text: "Check the tape is level.", pointSize: 12, isBold: true),
        P(text: "Square down from the nape.", pointSize: 12, isBold: false, isListItem: true),
        P(text: "Mark the armhole depth.", pointSize: 12, isBold: false, isListItem: true),
        P(text: "Drafting the back", pointSize: 16, isBold: true),
        P(text: "Start at the centre back line and square across. The back width is one eighth of the bust plus five and a half centimetres.", pointSize: 12, isBold: false)
    ]

    func testBodySizeIsTheMostCommonByCharacterCount() {
        XCTAssertEqual(WordImporter.mostCommonSize(in: handout), 12, accuracy: 0.001)
    }

    func testEmptyDocumentFallsBackToATwelvePointBody() {
        XCTAssertEqual(WordImporter.mostCommonSize(in: []), 12, accuracy: 0.001)
    }

    func testRealisticHandoutIsClassifiedCorrectly() {
        let blocks = WordImporter.classify(handout)
        XCTAssertEqual(blocks, [
            .heading("Bodice Block Draft", level: 1),
            .heading("Taking the measurements", level: 2),
            .paragraph("Measure the bust at the fullest point, keeping the tape level around the back. Record to the nearest half centimetre, and keep one finger under the tape."),
            .heading("Bust", level: 3),
            .heading("Waist", level: 3),
            .paragraph("Add 6 cm of ease across the bust before dividing."),
            .paragraph("Check the tape is level."),
            .listItem("Square down from the nape."),
            .listItem("Mark the armhole depth."),
            .heading("Drafting the back", level: 2),
            .paragraph("Start at the centre back line and square across. The back width is one eighth of the bust plus five and a half centimetres.")
        ])
    }

    /// The conservative rule: emphasis inside prose must not become a heading.
    func testBoldSentenceEndingInAPeriodStaysAParagraph() {
        let blocks = WordImporter.classify([
            P(text: "The body of this document is twelve point and reasonably long so that it sets the body size.", pointSize: 12, isBold: false),
            P(text: "Keep the tape level.", pointSize: 12, isBold: true)
        ])
        XCTAssertEqual(blocks.last, .paragraph("Keep the tape level."))
    }

    func testBoldShortLabelBecomesASmallHeading() {
        let blocks = WordImporter.classify([
            P(text: "The body of this document is twelve point and reasonably long so that it sets the body size.", pointSize: 12, isBold: false),
            P(text: "Back width", pointSize: 12, isBold: true)
        ])
        XCTAssertEqual(blocks.last, .heading("Back width", level: 3))
    }

    func testBlankParagraphsAreDropped() {
        let blocks = WordImporter.classify([
            P(text: "   ", pointSize: 12, isBold: false),
            P(text: "", pointSize: 12, isBold: false),
            P(text: "Something", pointSize: 12, isBold: false)
        ])
        XCTAssertEqual(blocks, [.paragraph("Something")])
    }

    func testTextIsTrimmed() {
        let blocks = WordImporter.classify([P(text: "  padded  \n", pointSize: 12, isBold: false)])
        XCTAssertEqual(blocks, [.paragraph("padded")])
    }

    func testListItemsWinOverSizeAndWeight() {
        let blocks = WordImporter.classify([
            P(text: "Body text long enough to set the body size for this little document.", pointSize: 12, isBold: false),
            P(text: "A big bold bullet", pointSize: 24, isBold: true, isListItem: true)
        ])
        XCTAssertEqual(blocks.last, .listItem("A big bold bullet"))
    }

    /// A document in which everything is one size should produce no headings at all.
    func testUniformDocumentProducesNoHeadings() {
        let uniform = (1...5).map { P(text: "Paragraph number \($0) with some ordinary body text in it.", pointSize: 11, isBold: false) }
        let blocks = WordImporter.classify(uniform)
        XCTAssertEqual(blocks.count, 5)
        XCTAssertTrue(blocks.allSatisfy { if case .paragraph = $0 { return true } else { return false } })
    }
}
