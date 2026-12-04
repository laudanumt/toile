import Foundation
import SwiftUI

/// Storing formatted text.
///
/// An AttributedString carrying SwiftUI attributes (bold, italic, underline) is encoded
/// with its attribute scope named explicitly — without the scope, the formatting is
/// silently dropped on the way out, which is the classic way rich text quietly becomes
/// plain text between one launch and the next.
public enum RichText {

    /// A box that tells the encoder which attributes to keep: SwiftUI's, plus Toile's
    /// own highlight, colour and heading keys. Text saved before those keys existed
    /// reads back unchanged, because the SwiftUI scope sits inside this one.
    private struct Box: Codable {
        @CodableConfiguration(from: \.toile) var text = AttributedString()
        init(_ text: AttributedString) { self.text = text }
    }

    public static func encode(_ text: AttributedString) -> Data? {
        try? JSONEncoder().encode(Box(text))
    }

    public static func decode(_ data: Data) -> AttributedString? {
        try? JSONDecoder().decode(Box.self, from: data).text
    }

    /// The words with no formatting, for searching and for anywhere plain text is needed.
    public static func plainText(_ text: AttributedString) -> String {
        String(text.characters)
    }

    /// Carries plain text forward into a rich block, so a block written before
    /// formatting existed is not blanked when it is next opened.
    public static func upgrade(plain: String?) -> AttributedString {
        AttributedString(plain ?? "")
    }

    /// Whether a run is bold, italic or underlined — used when drawing a PDF, where the
    /// SwiftUI font has to be turned back into a concrete typeface.
    public struct Traits: Equatable, Sendable {
        public var bold = false
        public var italic = false
        public var underline = false
        public var strikethrough = false
        public var colour: TextPalette?
        public var highlight: TextPalette?
        public var paragraph: ParagraphStyle = .body
        public init(bold: Bool = false, italic: Bool = false, underline: Bool = false,
                    strikethrough: Bool = false, colour: TextPalette? = nil,
                    highlight: TextPalette? = nil, paragraph: ParagraphStyle = .body) {
            self.bold = bold; self.italic = italic; self.underline = underline
            self.strikethrough = strikethrough; self.colour = colour
            self.highlight = highlight; self.paragraph = paragraph
        }

        public var isPlain: Bool {
            !bold && !italic && !underline && !strikethrough
                && colour == nil && highlight == nil && paragraph == .body
        }

        /// The element's traits with a run's on top: either one asking is enough.
        public func merged(with run: Traits) -> Traits {
            Traits(bold: bold || run.bold, italic: italic || run.italic,
                   underline: underline || run.underline,
                   strikethrough: strikethrough || run.strikethrough,
                   colour: run.colour ?? colour, highlight: run.highlight ?? highlight,
                   paragraph: run.paragraph != .body ? run.paragraph : paragraph)
        }
    }

    /// Splits formatted text into runs of uniform styling.
    public static func runs(of text: AttributedString) -> [(String, Traits)] {
        var out: [(String, Traits)] = []
        for run in text.runs {
            let piece = String(text[run.range].characters)
            guard !piece.isEmpty else { continue }
            var traits = Traits()
            if let resolved = run.font {
                // A fallback only, for text written before the intent below was stored.
                // SwiftUI's Font is opaque and its description shows just the OUTERMOST
                // modifier: Font.body.bold().italic() describes as ItalicModifier alone,
                // with no trace of the bold. So this can never see stacked traits, and
                // reading it as the source of truth is what loses bold-italic.
                let described = String(describing: resolved).lowercased()
                traits.bold = described.contains("bold") || described.contains("weight(heavy)")
                traits.italic = described.contains("italic")
            }
            // Foundation's own way of saying bold and italic, which is what text parsed
            // from markdown or imported from a document carries. Read as well as the
            // font, never instead of it, so neither source can cancel the other.
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.stronglyEmphasized) { traits.bold = true }
                if intent.contains(.emphasized) { traits.italic = true }
            }
            if run.underlineStyle != nil { traits.underline = true }
            if run.strikethroughStyle != nil
                || (run.inlinePresentationIntent ?? []).contains(.strikethrough) { traits.strikethrough = true }
            traits.colour = run.toileColour.flatMap(TextPalette.init(rawValue:))
            traits.highlight = run.toileHighlight.flatMap(TextPalette.init(rawValue:))
            traits.paragraph = run.toileParagraph.flatMap(ParagraphStyle.init(rawValue:)) ?? .body
            // A heading is bold by its role; reading its font must not say more.
            if traits.paragraph != .body {
                traits.bold = (run.inlinePresentationIntent ?? []).contains(.stronglyEmphasized)
            }
            out.append((piece, traits))
        }
        return out
    }

    /// Formatted text built from traits: the mirror image of `runs(of:)`, for code that
    /// has the traits in hand and no editor to lean on.
    ///
    /// The traits are written the same way the editor writes them — bold and italic as
    /// Font modifiers, underline as a line style — so the store only ever holds one
    /// representation of a formatted run.
    public static func attributed(_ pieces: [(text: String, traits: Traits)]) -> AttributedString {
        var out = AttributedString()
        for piece in pieces {
            guard !piece.text.isEmpty else { continue }
            var part = AttributedString(piece.text)
            if piece.traits.bold || piece.traits.italic {
                var font = Font.toile(.body)
                if piece.traits.bold { font = font.bold() }
                if piece.traits.italic { font = font.italic() }
                part.font = font
                // The font draws it; the intent records it. Both, because the font
                // alone cannot be read back when two traits are stacked.
                var intent: InlinePresentationIntent = []
                if piece.traits.bold { intent.insert(.stronglyEmphasized) }
                if piece.traits.italic { intent.insert(.emphasized) }
                part.inlinePresentationIntent = intent
            }
            if piece.traits.underline { part.underlineStyle = .single }
            out.append(part)
        }
        return out
    }
}
