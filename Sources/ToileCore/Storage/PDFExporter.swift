import Foundation
import CoreGraphics
import CoreText
import ImageIO

/// One piece of a handout, in the order it appears. Deliberately free of SwiftUI and
/// SwiftData so the exporter can be tested and reused on every platform.
///
/// Text carries its formatting: the three text cases take an `AttributedString` so bold,
/// italic and underline reach the page instead of being flattened on the way out.
/// One line of a table on the page. A heading names the group of rows beneath it
/// and carries no value of its own.
public struct PDFTableRow: Sendable {
    public var label: String
    public var value: String
    public var note: String?
    public var isHeading: Bool

    public init(label: String, value: String = "", note: String? = nil, isHeading: Bool = false) {
        self.label = label
        self.value = value
        self.note = note
        self.isHeading = isHeading
    }
}

public enum PDFElement: Sendable {
    case heading(AttributedString)
    case subheading(AttributedString)
    case paragraph(AttributedString)
    case table(title: String?, rows: [PDFTableRow])
    case image(Data)
    /// A pattern card drawn as the printed form, not as a list.
    case patternCard(PatternCardPDF)
    case spacer(CGFloat)
    case pageBreak
}

/// What the PDF needs to draw a pattern card: its words and its pictures as data.
public struct PatternCardPDF: Sendable {
    /// A picture and where it sits in its box: where you put it, or nil to fit it
    /// into its place in the grid.
    public struct Picture: Sendable {
        public var data: Data
        public var placement: PatternCard.Placement?
        public init(data: Data, placement: PatternCard.Placement?) {
            self.data = data
            self.placement = placement
        }
    }
    public var card: PatternCard
    public var flatSketch: Data?
    public var sketches: [Picture]
    public var swatches: [Picture]
    public init(card: PatternCard, flatSketch: Data? = nil, sketches: [Picture] = [], swatches: [Picture] = []) {
        self.card = card
        self.flatSketch = flatSketch
        self.sketches = sketches
        self.swatches = swatches
    }
}

extension PDFElement {

    // Plain-text conveniences. A caller that only has a String keeps working unchanged,
    // and a caller that has formatted text passes the block's `richText` instead; the
    // two overloads differ only in the type of the argument.
    public static func heading(_ text: String) -> PDFElement { .heading(AttributedString(text)) }
    public static func subheading(_ text: String) -> PDFElement { .subheading(AttributedString(text)) }
    public static func paragraph(_ text: String) -> PDFElement { .paragraph(AttributedString(text)) }
}

public struct PDFPageSize: Sendable {
    public let size: CGSize
    public static let letter = PDFPageSize(size: CGSize(width: 612, height: 792))
    public static let a4 = PDFPageSize(size: CGSize(width: 595.28, height: 841.89))
    public init(size: CGSize) { self.size = size }
}

/// Turns the app's formatted text into something CoreText can draw. It lives outside the
/// renderer so the conversion can be checked without a graphics context: the formatting
/// used to be lost here, so it is the part worth testing on its own.
struct PDFTextStyler: Sendable {

    /// Every element draws in this family; only the traits change from run to run.
    static let familyName = "Helvetica"

    let lineSpacing: CGFloat

    init(lineSpacing: CGFloat) {
        self.lineSpacing = lineSpacing
    }

    /// A face for the traits asked for.
    ///
    /// The bold or italic cut is found by copying the base font with symbolic traits
    /// rather than by naming a face such as "Helvetica-BoldOblique": a name that is not
    /// installed on the machine comes back as a plain face with no error, which is how
    /// bold silently turns back into regular.
    func font(size: CGFloat, traits: RichText.Traits) -> CTFont {
        let base = CTFontCreateWithName(PDFTextStyler.familyName as CFString, size, nil)

        var symbolic: CTFontSymbolicTraits = []
        if traits.bold { symbolic.insert(.traitBold) }
        if traits.italic { symbolic.insert(.traitItalic) }
        // An unstyled run must come out exactly as it did before formatting existed.
        guard !symbolic.isEmpty else { return base }

        if let styled = CTFontCreateCopyWithSymbolicTraits(base, size, nil, symbolic, symbolic) {
            return styled
        }

        // Second try: ask for the family and the traits as a descriptor. Still no
        // guessed face name.
        let traitsAttributes: [String: Any] = [kCTFontSymbolicTrait as String: symbolic.rawValue]
        let attributes: [String: Any] = [
            kCTFontFamilyNameAttribute as String: PDFTextStyler.familyName,
            kCTFontTraitsAttribute as String: traitsAttributes
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    /// The paragraph style, built fresh each time: the settings pointer must not outlive
    /// the closure, so the style is created inside it rather than assembled and used later.
    func paragraphStyle() -> CTParagraphStyle {
        var spacing = lineSpacing
        return withUnsafeMutablePointer(to: &spacing) { pointer in
            var settings = [CTParagraphStyleSetting(
                spec: .lineSpacingAdjustment,
                valueSize: MemoryLayout<CGFloat>.size,
                value: pointer)]
            return CTParagraphStyleCreate(&settings, settings.count)
        }
    }

    func attributes(size: CGFloat,
                    traits: RichText.Traits,
                    grey: Bool) -> [NSAttributedString.Key: Any] {
        let result_highlight: CGColor?
        var colour = grey
            ? CGColor(gray: 0.45, alpha: 1)
            : CGColor(gray: 0.08, alpha: 1)
        if let picked = traits.colour, !grey {
            colour = CGColor(red: picked.rgb.red, green: picked.rgb.green, blue: picked.rgb.blue, alpha: 1)
        }
        if let marker = traits.highlight {
            // CoreText does not draw a background, so a highlight shows as a thick
            // coloured underline in the highlighter's colour.
            result_highlight = CGColor(red: marker.rgb.red, green: marker.rgb.green, blue: marker.rgb.blue, alpha: 0.45)
        } else {
            result_highlight = nil
        }

        var result: [NSAttributedString.Key: Any] = [
            kCTFontAttributeName as NSAttributedString.Key: font(size: size, traits: traits),
            kCTForegroundColorAttributeName as NSAttributedString.Key: colour,
            kCTParagraphStyleAttributeName as NSAttributedString.Key: paragraphStyle()
        ]
        if traits.underline {
            result[kCTUnderlineStyleAttributeName as NSAttributedString.Key] =
                CTUnderlineStyle.single.rawValue
        } else if let marker = result_highlight {
            result[kCTUnderlineStyleAttributeName as NSAttributedString.Key] =
                CTUnderlineStyle.thick.rawValue
            result[kCTUnderlineColorAttributeName as NSAttributedString.Key] = marker
        }
        return result
    }

    /// Plain text, for the parts of a handout that have no formatting of their own:
    /// the footer and the measurement table.
    func attributed(_ text: String,
                    size: CGFloat,
                    traits: RichText.Traits = RichText.Traits(),
                    grey: Bool = false) -> NSAttributedString {
        NSAttributedString(string: text,
                           attributes: attributes(size: size, traits: traits, grey: grey))
    }

    /// Formatted text, one CoreText run per run of uniform styling.
    ///
    /// `traits` are the element's own: a heading is bold whatever its runs say, and a
    /// bold run inside a heading stays bold rather than cancelling it. The size always
    /// comes from Options, because a run can say "bold" but never "bold at 9 point" —
    /// so an unsized run inherits the element's size instead of a hardcoded one.
    func attributed(_ text: AttributedString,
                    size: CGFloat,
                    traits: RichText.Traits = RichText.Traits(),
                    grey: Bool = false) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (piece, runTraits) in RichText.runs(of: text) {
            var merged = traits.merged(with: runTraits)
            // Headings written inside a text block: bigger and bold, in proportion to
            // the element's own size, so a heading in a paragraph matches the page's.
            var runSize = size
            switch runTraits.paragraph {
            case .heading: runSize = size * 20 / 11; merged.bold = true
            case .subheading: runSize = size * 14 / 11; merged.bold = true
            case .body: break
            }
            result.append(NSAttributedString(
                string: piece,
                attributes: attributes(size: runSize, traits: merged, grey: grey)))
        }
        return result
    }
}

public struct HandoutPDFExporter {

    public struct Options: Sendable {
        public var pageSize: PDFPageSize = .letter
        public var margin: CGFloat = 54          // 0.75 inch
        public var bodyFontSize: CGFloat = 11
        public var headingFontSize: CGFloat = 20
        public var subheadingFontSize: CGFloat = 14
        public var lineSpacing: CGFloat = 3
        public var footerText: String?
        public init() {}
    }

    public enum ExportError: Error, LocalizedError {
        case couldNotCreateContext
        public var errorDescription: String? { "Could not start a PDF." }
    }

    public static func makePDF(title: String,
                               elements: [PDFElement],
                               options: Options = Options()) throws -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else {
            throw ExportError.couldNotCreateContext
        }
        var mediaBox = CGRect(origin: .zero, size: options.pageSize.size)
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw ExportError.couldNotCreateContext
        }

        var renderer = Renderer(context: context, box: mediaBox, options: options)
        renderer.beginPage()
        if !title.isEmpty { renderer.draw(.heading(title)) }
        for element in elements { renderer.draw(element) }
        renderer.endPage()
        context.closePDF()
        return data as Data
    }

    // MARK: layout

    private struct Renderer {
        let context: CGContext
        let box: CGRect
        let options: Options
        var cursorY: CGFloat = 0
        var pageNumber = 0
        var pageOpen = false

        var contentWidth: CGFloat { box.width - options.margin * 2 }
        var topY: CGFloat { box.height - options.margin }
        var bottomY: CGFloat { options.margin + (options.footerText == nil ? 0 : 20) }

        /// Cheap to rebuild and it holds no drawing state, so it is made on demand
        /// rather than threaded through the memberwise init.
        var styler: PDFTextStyler { PDFTextStyler(lineSpacing: options.lineSpacing) }

        mutating func beginPage() {
            context.beginPage(mediaBox: nil)
            pageOpen = true
            pageNumber += 1
            cursorY = topY
        }

        mutating func endPage() {
            guard pageOpen else { return }
            if let footer = options.footerText {
                let footerLine = "\(footer)   ·   \(pageNumber)"
                let text = styler.attributed(footerLine, size: 8, grey: true)
                let line = CTLineCreateWithAttributedString(text)
                context.textPosition = CGPoint(x: options.margin, y: options.margin * 0.6)
                CTLineDraw(line, context)
            }
            context.endPage()
            pageOpen = false
        }

        mutating func newPage() {
            endPage()
            beginPage()
        }

        mutating func ensure(_ height: CGFloat) {
            if cursorY - height < bottomY { newPage() }
        }

        mutating func draw(_ element: PDFElement) {
            switch element {
            case .pageBreak:
                newPage()

            case .spacer(let h):
                cursorY -= h

            case .heading(let text):
                cursorY -= 6
                flow(styler.attributed(text,
                                       size: options.headingFontSize,
                                       traits: RichText.Traits(bold: true)))
                cursorY -= 8

            case .subheading(let text):
                cursorY -= 10
                flow(styler.attributed(text,
                                       size: options.subheadingFontSize,
                                       traits: RichText.Traits(bold: true)))
                cursorY -= 4

            case .paragraph(let text):
                guard !text.characters.isEmpty else { cursorY -= 6; return }
                flow(styler.attributed(text, size: options.bodyFontSize))
                cursorY -= 8

            case .table(let title, let rows):
                if let title { draw(.subheading(title)) }
                drawTable(rows)
                cursorY -= 10

            case .image(let data):
                drawImage(data)
                cursorY -= 10

            case .patternCard(let card):
                drawPatternCard(card)
                cursorY -= 10
            }
        }

        /// Flows text down the page, breaking to a new page as many times as needed.
        /// Formatting rides along: the leftover is an attributed substring, so a run that
        /// straddles a page break keeps its face on both sides.
        mutating func flow(_ string: NSAttributedString) {
            var remaining = string
            var guardCounter = 0

            while remaining.length > 0 {
                guardCounter += 1
                if guardCounter > 500 { return }   // never spin on an unplaceable glyph

                let available = cursorY - bottomY
                if available < options.bodyFontSize * 1.5 {
                    newPage()
                    continue
                }

                let rect = CGRect(x: options.margin, y: cursorY - available,
                                  width: contentWidth, height: available)
                let framesetter = CTFramesetterCreateWithAttributedString(remaining)
                let path = CGPath(rect: rect, transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)

                CTFrameDraw(frame, context)

                let visible = CTFrameGetVisibleStringRange(frame)
                let used = usedHeight(of: frame, in: rect)
                cursorY = rect.maxY - used

                if visible.length <= 0 {
                    // Nothing fitted even on a fresh page: stop rather than loop.
                    if cursorY >= topY - 1 { return }
                    newPage()
                    continue
                }
                if visible.length >= remaining.length { return }
                remaining = remaining.attributedSubstring(
                    from: NSRange(location: visible.length, length: remaining.length - visible.length))
                newPage()
            }
        }

        func usedHeight(of frame: CTFrame, in rect: CGRect) -> CGFloat {
            guard let lines = CTFrameGetLines(frame) as? [CTLine], !lines.isEmpty else { return 0 }
            var origins = [CGPoint](repeating: .zero, count: lines.count)
            CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
            guard let lastOrigin = origins.last, let lastLine = lines.last else { return 0 }
            var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            CTLineGetTypographicBounds(lastLine, &ascent, &descent, &leading)
            let bottomOfLastLine = rect.minY + lastOrigin.y - descent
            return max(0, rect.maxY - bottomOfLastLine)
        }

        mutating func drawTable(_ rows: [PDFTableRow]) {
            let rowHeight = options.bodyFontSize + 10
            let valueColumnWidth: CGFloat = 110

            for row in rows {
                ensure(rowHeight)

                let baseline = cursorY - options.bodyFontSize - 2

                if row.isHeading {
                    // A band the width of the page, as on screen: the warm tint is
                    // too faint to survive printing, so it prints a light grey.
                    context.saveGState()
                    context.setFillColor(gray: 0.92, alpha: 1)
                    context.fill(CGRect(x: options.margin, y: cursorY - rowHeight + 2,
                                        width: contentWidth, height: rowHeight - 2))
                    context.restoreGState()

                    let heading = CTLineCreateWithAttributedString(
                        styler.attributed(row.label.uppercased(),
                                          size: options.bodyFontSize - 2,
                                          traits: RichText.Traits(bold: true)))
                    context.textPosition = CGPoint(x: options.margin + 4, y: baseline)
                    CTLineDraw(heading, context)
                    cursorY -= rowHeight
                    continue
                }

                let label = CTLineCreateWithAttributedString(
                    styler.attributed(row.label, size: options.bodyFontSize))
                context.textPosition = CGPoint(x: options.margin, y: baseline)
                CTLineDraw(label, context)

                let value = CTLineCreateWithAttributedString(
                    styler.attributed(row.value,
                                      size: options.bodyFontSize,
                                      traits: RichText.Traits(bold: true)))
                let valueWidth = CTLineGetTypographicBounds(value, nil, nil, nil)
                let valueX = options.margin + contentWidth - CGFloat(valueWidth)
                context.textPosition = CGPoint(x: valueX, y: baseline)
                CTLineDraw(value, context)

                if let note = row.note, !note.isEmpty {
                    let noteLine = CTLineCreateWithAttributedString(
                        styler.attributed(note, size: options.bodyFontSize - 2, grey: true))
                    let noteX = options.margin + contentWidth - valueColumnWidth - 180
                    context.textPosition = CGPoint(x: max(options.margin + 160, noteX), y: baseline)
                    CTLineDraw(noteLine, context)
                }

                // A hairline under each row, the way a drafting table reads on paper.
                context.saveGState()
                context.setStrokeColor(gray: 0.85, alpha: 1)
                context.setLineWidth(0.5)
                context.move(to: CGPoint(x: options.margin, y: cursorY - rowHeight + 2))
                context.addLine(to: CGPoint(x: options.margin + contentWidth, y: cursorY - rowHeight + 2))
                context.strokePath()
                context.restoreGState()

                cursorY -= rowHeight
            }
        }

        // MARK: pattern card

        /// One line of text at a baseline, cut short with "…" if it would run past
        /// `width`.
        func text(_ string: String, x: CGFloat, baseline: CGFloat, width: CGFloat,
                  size: CGFloat, bold: Bool = false, grey: Bool = false, centred: Bool = false) {
            guard !string.isEmpty, width > 4 else { return }
            let attributed = styler.attributed(string, size: size,
                                               traits: RichText.Traits(bold: bold), grey: grey)
            var line = CTLineCreateWithAttributedString(attributed)
            if CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) > width,
               let ellipsis = Optional(CTLineCreateWithAttributedString(
                    styler.attributed("…", size: size, grey: grey))),
               let cut = CTLineCreateTruncatedLine(line, Double(width), .end, ellipsis) {
                line = cut
            }
            let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            context.textPosition = CGPoint(x: centred ? x + (width - lineWidth) / 2 : x, y: baseline)
            CTLineDraw(line, context)
        }

        func hairline(from a: CGPoint, to b: CGPoint, gray: CGFloat = 0.78) {
            context.saveGState()
            context.setStrokeColor(gray: gray, alpha: 1)
            context.setLineWidth(0.6)
            context.move(to: a)
            context.addLine(to: b)
            context.strokePath()
            context.restoreGState()
        }

        /// A box with its title in a grey band across the top. Gives back the area
        /// under the band.
        func panel(_ title: String, _ rect: CGRect) -> CGRect {
            let band: CGFloat = 18
            context.saveGState()
            context.setFillColor(gray: 0.95, alpha: 1)
            context.fill(CGRect(x: rect.minX, y: rect.maxY - band, width: rect.width, height: band))
            context.setStrokeColor(gray: 0.55, alpha: 1)
            context.setLineWidth(0.8)
            context.stroke(rect)
            context.restoreGState()
            hairline(from: CGPoint(x: rect.minX, y: rect.maxY - band),
                     to: CGPoint(x: rect.maxX, y: rect.maxY - band), gray: 0.55)
            text(title.uppercased(), x: rect.minX, baseline: rect.maxY - band + 5.5, width: rect.width,
                 size: 8.5, bold: true, grey: true, centred: true)
            return CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - band)
        }

        func image(_ data: Data) -> CGImage? {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }

        /// Draws a picture as large as fits in `rect`, centred, without stretching it.
        func fit(_ picture: CGImage, in rect: CGRect) {
            let aspect = CGFloat(picture.width) / CGFloat(max(picture.height, 1))
            var size = CGSize(width: rect.width, height: rect.width / aspect)
            if size.height > rect.height { size = CGSize(width: rect.height * aspect, height: rect.height) }
            context.draw(picture, in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                             width: size.width, height: size.height))
        }

        /// Pictures where you put them in the box, at the size you gave them, cut
        /// off at the box's edges as they are on screen.
        func gallery(_ pictures: [PatternCardPDF.Picture], in area: CGRect) {
            context.saveGState()
            context.clip(to: area)
            for (index, picture) in pictures.enumerated() {
                guard let drawn = image(picture.data) else { continue }
                let p = picture.placement ?? PatternCard.fitted(
                    aspect: Double(drawn.width) / Double(max(drawn.height, 1)),
                    boxAspect: Double(area.width / max(area.height, 1)),
                    in: PatternCard.gridCell(index: index, count: pictures.count))
                let width = area.width * CGFloat(p.width)
                let height = width * CGFloat(drawn.height) / CGFloat(max(drawn.width, 1))
                let top = area.maxY - area.height * CGFloat(p.y)
                context.draw(drawn, in: CGRect(x: area.minX + area.width * CGFloat(p.x), y: top - height,
                                               width: width, height: height))
            }
            context.restoreGState()
        }

        /// The card as printed: details in two columns around the flat sketch, then
        /// Pieces beside Sketches and Notes beside Swatches. Kept on one page.
        mutating func drawPatternCard(_ pdf: PatternCardPDF) {
            let card = pdf.card
            let x0 = options.margin
            let width = contentWidth
            let gap: CGFloat = 12
            // 21 lines, the header and Total fit a letter page with the rest of the card.
            let rowHeight: CGFloat = 16

            let headerHeight: CGFloat = 3 * 24 + 6
            // Always at least the paper card's 21 piece lines, filled in or not.
            let pieceLines = max(card.pieces.rows.count, PatternCard.pieceLines)
            let piecesHeight = 18 + rowHeight * CGFloat(pieceLines + 2) + 2
            var notesHeight = max(110, 18 + 22 * CGFloat(card.notes.count) + 6)
            let total = headerHeight + gap + piecesHeight + gap + notesHeight
            if cursorY - total < bottomY, cursorY < topY - 1 { newPage() }
            // Like the paper form, the card runs to the foot of the page: the spare
            // room becomes blank lines under Notes.
            notesHeight += max(0, cursorY - bottomY - total)

            // Details, around the flat sketch.
            let circle: CGFloat = 70
            let fieldWidth = (width - circle - 2 * 20) / 2
            let top = cursorY
            func fields(_ list: [PatternCard.Field], x: CGFloat) {
                for (i, field) in list.enumerated() {
                    let lineY = top - CGFloat(i + 1) * 24
                    let label = CTLineCreateWithAttributedString(styler.attributed(field.label, size: 8.5, grey: true))
                    let labelWidth = CGFloat(CTLineGetTypographicBounds(label, nil, nil, nil))
                    text(field.label, x: x, baseline: lineY + 6, width: fieldWidth, size: 8.5, grey: true)
                    text(field.value, x: x + labelWidth + 6, baseline: lineY + 6,
                         width: fieldWidth - labelWidth - 6, size: 10)
                    hairline(from: CGPoint(x: x, y: lineY), to: CGPoint(x: x + fieldWidth, y: lineY))
                }
            }
            fields(card.leftFields, x: x0)
            fields(card.rightFields, x: x0 + width - fieldWidth)
            let circleRect = CGRect(x: x0 + width / 2 - circle / 2, y: top - headerHeight / 2 - circle / 2 - 3,
                                    width: circle, height: circle)
            context.saveGState()
            context.setStrokeColor(gray: 0.7, alpha: 1)
            context.setLineWidth(0.8)
            context.strokeEllipse(in: circleRect)
            if let data = pdf.flatSketch, let picture = image(data) {
                context.addEllipse(in: circleRect.insetBy(dx: 1, dy: 1))
                context.clip()
                fit(picture, in: circleRect.insetBy(dx: 8, dy: 8))
            }
            context.restoreGState()

            // Pieces beside Sketches.
            let half = (width - gap) / 2
            var y = top - headerHeight - gap
            let piecesRect = CGRect(x: x0, y: y - piecesHeight, width: half, height: piecesHeight)
            let piecesArea = panel("Pieces", piecesRect)
            let numberColumn: CGFloat = 52
            let columnXs: [CGFloat] = card.pieces.columns.indices.map { index in
                index == 0 ? piecesArea.minX
                    : piecesArea.maxX - numberColumn * CGFloat(card.pieces.columns.count - index)
            }
            func columnWidth(_ index: Int) -> CGFloat {
                (index + 1 < columnXs.count ? columnXs[index + 1] : piecesArea.maxX) - columnXs[index]
            }
            var rowTop = piecesArea.maxY
            func tableRow(_ cells: [String], header: Bool = false, bold: Bool = false) {
                for (index, cell) in cells.enumerated() where index < columnXs.count {
                    text(cell, x: columnXs[index] + 5, baseline: rowTop - rowHeight + 5,
                         width: columnWidth(index) - 10, size: header ? 8.5 : 9.5, bold: bold, grey: header)
                }
                rowTop -= rowHeight
                hairline(from: CGPoint(x: piecesArea.minX, y: rowTop), to: CGPoint(x: piecesArea.maxX, y: rowTop))
            }
            tableRow(card.pieces.columns.map(\.title), header: true)
            for row in card.pieces.rows { tableRow(row.cells) }
            for _ in 0..<max(0, pieceLines - card.pieces.rows.count) { tableRow([]) }
            if card.pieces.showsTotal {
                tableRow(["Total"] + card.pieces.columns.indices.dropFirst().map { card.pieces.totalText(ofColumn: $0) },
                         bold: true)
            }
            for x in columnXs.dropFirst() {
                hairline(from: CGPoint(x: x, y: piecesArea.maxY), to: CGPoint(x: x, y: piecesRect.minY))
            }
            let sketchesRect = CGRect(x: x0 + half + gap, y: y - piecesHeight, width: half, height: piecesHeight)
            gallery(pdf.sketches, in: panel("Sketches", sketchesRect))

            // Notes beside Swatches.
            y -= piecesHeight + gap
            let notesRect = CGRect(x: x0, y: y - notesHeight, width: half, height: notesHeight)
            let notesArea = panel("Notes", notesRect)
            for (i, note) in card.notes.enumerated() {
                let lineY = notesArea.maxY - CGFloat(i + 1) * 22
                let label = CTLineCreateWithAttributedString(styler.attributed(note.label + ":", size: 8.5, grey: true))
                let labelWidth = CGFloat(CTLineGetTypographicBounds(label, nil, nil, nil))
                text(note.label + ":", x: notesArea.minX + 5, baseline: lineY + 7, width: half - 10, size: 8.5, grey: true)
                text(note.value, x: notesArea.minX + 5 + labelWidth + 5, baseline: lineY + 7,
                     width: half - labelWidth - 15, size: 9.5)
                hairline(from: CGPoint(x: notesArea.minX, y: lineY), to: CGPoint(x: notesArea.maxX, y: lineY))
            }
            // Blank lines below the labelled ones, as on the card.
            var blankY = notesArea.maxY - CGFloat(card.notes.count + 1) * 22
            while blankY > notesArea.minY + 8 {
                hairline(from: CGPoint(x: notesArea.minX, y: blankY), to: CGPoint(x: notesArea.maxX, y: blankY))
                blankY -= 22
            }
            let swatchesRect = CGRect(x: x0 + half + gap, y: y - notesHeight, width: half, height: notesHeight)
            gallery(pdf.swatches, in: panel("Swatches", swatchesRect))

            cursorY = y - notesHeight
        }

        mutating func drawImage(_ data: Data) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }

            let aspect = CGFloat(image.height) / CGFloat(max(image.width, 1))
            var width = contentWidth
            var height = width * aspect

            let maxHeight = topY - bottomY
            if height > maxHeight {
                height = maxHeight
                width = height / max(aspect, 0.0001)
            }
            ensure(height)

            let rect = CGRect(x: options.margin, y: cursorY - height, width: width, height: height)
            context.draw(image, in: rect)
            cursorY -= height
        }
    }
}
