import Foundation
import SwiftUI

// MARK: - what a text block can carry

/// A paragraph's role: Notes' Heading, Subheading and Body.
public enum ParagraphStyle: String, CaseIterable, Sendable, Codable {
    case heading, subheading, body

    public var title: String {
        switch self {
        case .heading: return "Heading"
        case .subheading: return "Subheading"
        case .body: return "Body"
        }
    }
}

/// The three list kinds Notes offers.
public enum ListStyle: String, CaseIterable, Sendable {
    case dashed, bulleted, numbered
}

/// The colours offered for text and for the highlighter, by name so they survive
/// saving and syncing, and so a PDF can draw the same colour.
public enum TextPalette: String, CaseIterable, Sendable, Identifiable {
    case purple, pink, orange, mint, blue

    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }

    public var rgb: (red: Double, green: Double, blue: Double) {
        switch self {
        case .purple: return (0.69, 0.32, 0.87)
        case .pink: return (1.00, 0.18, 0.47)
        case .orange: return (1.00, 0.58, 0.00)
        case .mint: return (0.00, 0.70, 0.62)
        case .blue: return (0.00, 0.48, 1.00)
        }
    }

    /// The colour as text.
    public var color: Color { Color(red: rgb.red, green: rgb.green, blue: rgb.blue) }
    /// The colour as a highlighter stroke behind text.
    public var highlight: Color { color.opacity(0.28) }
}

// Toile's own attributes. They are the record of the writer's formatting; the colours
// and fonts on screen are drawn from them. Kept apart from the drawn colours because
// the calculator repaints colours on "=" lines, and a highlight must outlive that.

public enum ToileHighlightAttribute: CodableAttributedStringKey {
    public typealias Value = String
    public static let name = "toile.highlight"
}

public enum ToileColourAttribute: CodableAttributedStringKey {
    public typealias Value = String
    public static let name = "toile.colour"
}

public enum ToileParagraphAttribute: CodableAttributedStringKey {
    public typealias Value = String
    public static let name = "toile.paragraph"
}

extension AttributeScopes {
    /// Everything SwiftUI stores, plus Toile's own keys. This is the scope text blocks
    /// are saved with, so the new keys sync through iCloud with the rest.
    public struct ToileAttributes: AttributeScope {
        public let toileHighlight: ToileHighlightAttribute
        public let toileColour: ToileColourAttribute
        public let toileParagraph: ToileParagraphAttribute
        public let swiftUI: SwiftUIAttributes
    }

    public var toile: ToileAttributes.Type { ToileAttributes.self }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(
        dynamicMember keyPath: KeyPath<AttributeScopes.ToileAttributes, T>
    ) -> T {
        self[T.self]
    }
}

// MARK: - the state the Format panel shows

/// What is in force where the cursor is, so the panel can light up the right buttons.
public struct FormatState: Equatable, Sendable {
    public var paragraph: ParagraphStyle = .body
    public var bold = false
    public var italic = false
    public var underline = false
    public var strikethrough = false
    public var highlight: TextPalette?
    public var colour: TextPalette?
    public var list: ListStyle?
    public var quote = false
    public var indent = 0
    public init() {}
}

/// Everything the Format panel, the keyboard shortcuts and the menu can ask for.
public enum FormatAction: Sendable, Equatable {
    case paragraph(ParagraphStyle)
    case bold, italic, underline, strikethrough
    case highlight(TextPalette?)
    case colour(TextPalette?)
    case list(ListStyle)
    case indent, outdent
    case quote
}

// MARK: - the rules

/// Formatting as one set of rules for every text block on every device.
///
/// Character formatting lives in attributes. Lists, indents and quotes live in the
/// words themselves, as a marker at the start of the line ("• ", "– ", "1. ", a tab,
/// a bar). That way they survive everything text goes through without special care:
/// saving, syncing, copying a block, searching, the PDF and the calculator.
public enum TextFormatting {

    public static let bullet = "\u{2022} "
    public static let dash = "\u{2013} "
    public static let quoteMark = "\u{258E} "

    // MARK: fonts and colours

    /// The font for a run: its paragraph role, then bold and italic on top.
    public static func font(_ paragraph: ParagraphStyle, bold: Bool, italic: Bool) -> Font {
        var font: Font
        switch paragraph {
        case .heading: font = Font.toile(.title2).bold()
        case .subheading: font = Font.toile(.title3).bold()
        case .body: font = Font.toile(.body)
        }
        if bold { font = font.bold() }
        if italic { font = font.italic() }
        return font
    }

    /// Redraws what Toile's own keys say: highlight and text colour, and the size of
    /// headings. Clears drawn colours that no key asks for. Runs that have no heading
    /// key keep their font, so bold made with the system shortcut is not lost.
    public static func render(_ text: AttributedString) -> AttributedString {
        var out = text
        for run in out.runs {
            let range = run.range
            out[range].backgroundColor = run.toileHighlight.flatMap(TextPalette.init(rawValue:))?.highlight
            out[range].foregroundColor = run.toileColour.flatMap(TextPalette.init(rawValue:))?.color
            if let style = run.toileParagraph.flatMap(ParagraphStyle.init(rawValue:)) {
                let intent = run.inlinePresentationIntent ?? []
                out[range].font = font(style, bold: intent.contains(.stronglyEmphasized),
                                       italic: intent.contains(.emphasized))
            }
            if (run.inlinePresentationIntent ?? []).contains(.strikethrough), run.strikethroughStyle == nil {
                out[range].strikethroughStyle = .single
            }
        }
        return out
    }

    // MARK: lines

    /// The marker at the start of a line.
    public struct LinePrefix: Equatable, Sendable {
        public var indent = 0
        public var quote = false
        public var list: ListStyle?
        public var number: Int?
        /// Characters the whole marker takes, tabs included.
        public var length = 0

        public var isEmpty: Bool { length == 0 }

        /// The marker written out, as it goes at the start of a line.
        public var text: String {
            var s = String(repeating: "\t", count: indent)
            if quote { s += TextFormatting.quoteMark }
            switch list {
            case .dashed: s += TextFormatting.dash
            case .bulleted: s += TextFormatting.bullet
            case .numbered: s += "\(number ?? 1). "
            case nil: break
            }
            return s
        }
    }

    /// Reads a line's marker.
    public static func prefix(of line: Substring) -> LinePrefix {
        var p = LinePrefix()
        var rest = line[...]
        while rest.first == "\t" { p.indent += 1; rest = rest.dropFirst() }
        if rest.hasPrefix(quoteMark) { p.quote = true; rest = rest.dropFirst(quoteMark.count) }
        if rest.hasPrefix(bullet) {
            p.list = .bulleted; rest = rest.dropFirst(bullet.count)
        } else if rest.hasPrefix(dash) {
            p.list = .dashed; rest = rest.dropFirst(dash.count)
        } else {
            let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
            if !digits.isEmpty, digits.count <= 3 {
                let after = rest.dropFirst(digits.count)
                if after.hasPrefix(". ") {
                    p.list = .numbered
                    p.number = Int(digits)
                    rest = after.dropFirst(2)
                }
            }
        }
        p.length = line.count - rest.count
        return p
    }

    public static func prefix(of line: String) -> LinePrefix { prefix(of: line[...]) }

    /// A line's words without its marker: what the calculator reads.
    public static func content(of line: String) -> String {
        String(line.dropFirst(prefix(of: line).length))
    }

    /// The lines a selection touches, as character offsets (newline excluded).
    public static func lines(in plain: String, from lower: Int, to upper: Int) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start = 0
        let lines = plain.split(separator: "\n", omittingEmptySubsequences: false)
        for line in lines {
            let end = start + line.count
            let touches: Bool
            if lower == upper {
                touches = lower >= start && lower <= end
            } else {
                touches = start < upper && end >= lower && !(start == upper)
            }
            if touches { result.append(start..<end) }
            start = end + 1
        }
        return result
    }

    private static func index(_ text: AttributedString, _ offset: Int) -> AttributedString.Index {
        text.characters.index(text.startIndex, offsetBy: offset)
    }

    /// The attributes a marker should wear: the line's own look, minus the decoration
    /// that belongs to words, not to a bullet.
    private static func markerAttributes(_ text: AttributedString, at offset: Int) -> AttributeContainer {
        guard offset < text.characters.count else { return AttributeContainer() }
        let i = index(text, offset)
        var container = text[i..<text.characters.index(after: i)].runs.first?.attributes ?? AttributeContainer()
        container.toileHighlight = nil
        container.backgroundColor = nil
        container.underlineStyle = nil
        container.strikethroughStyle = nil
        return container
    }

    /// Swaps a line's marker for another, keeping the words after it.
    private static func setPrefix(_ new: LinePrefix, line: Range<Int>, in text: inout AttributedString) {
        let plain = String(text.characters)
        let lineText = plain.dropFirst(line.lowerBound).prefix(line.count)
        let old = prefix(of: lineText)
        let marker = AttributedString(new.text, attributes: markerAttributes(text, at: line.lowerBound + old.length))
        let range = index(text, line.lowerBound)..<index(text, line.lowerBound + old.length)
        text.replaceSubrange(range, with: marker)
    }

    /// Applies a line-level change to the lines between two offsets. Returns how far
    /// each line moved, so the caller can keep the cursor in its place.
    @discardableResult
    public static func apply(_ action: FormatAction, from lower: Int, to upper: Int,
                             in text: inout AttributedString) -> [(line: Int, delta: Int)] {
        let plain = String(text.characters)
        let ranges = lines(in: plain, from: lower, to: upper)
        guard !ranges.isEmpty else { return [] }
        let prefixes = ranges.map { prefix(of: plain.dropFirst($0.lowerBound).prefix($0.count)) }

        var newPrefixes = prefixes
        switch action {
        case .list(let style):
            let allHave = prefixes.allSatisfy { $0.list == style }
            var number = 1
            if style == .numbered, !allHave, let first = ranges.first, first.lowerBound > 0 {
                // Carry on from a numbered line just above.
                let above = plain.prefix(first.lowerBound - 1)
                let aboveLine = above.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
                let p = prefix(of: aboveLine)
                if p.list == .numbered { number = (p.number ?? 0) + 1 }
            }
            for i in newPrefixes.indices {
                if allHave {
                    newPrefixes[i].list = nil; newPrefixes[i].number = nil
                } else {
                    newPrefixes[i].list = style
                    newPrefixes[i].number = style == .numbered ? number : nil
                    number += 1
                }
            }
        case .indent:
            for i in newPrefixes.indices { newPrefixes[i].indent = min(newPrefixes[i].indent + 1, 8) }
        case .outdent:
            for i in newPrefixes.indices { newPrefixes[i].indent = max(newPrefixes[i].indent - 1, 0) }
        case .quote:
            let allQuoted = prefixes.allSatisfy(\.quote)
            for i in newPrefixes.indices { newPrefixes[i].quote = !allQuoted }
        default:
            return []
        }

        var moves: [(Int, Int)] = []
        // Last line first, so the offsets of the lines above stay true.
        for i in ranges.indices.reversed() where newPrefixes[i].text != prefixes[i].text {
            setPrefix(newPrefixes[i], line: ranges[i], in: &text)
            moves.append((ranges[i].lowerBound, newPrefixes[i].text.count - prefixes[i].length))
        }
        return moves.reversed()
    }

    /// Sets the paragraph role of the lines between two offsets.
    public static func setParagraph(_ style: ParagraphStyle, from lower: Int, to upper: Int,
                                    in text: inout AttributedString) {
        let plain = String(text.characters)
        for line in lines(in: plain, from: lower, to: upper) where !line.isEmpty {
            let range = index(text, line.lowerBound)..<index(text, line.upperBound)
            for run in text[range].runs {
                let intent = run.inlinePresentationIntent ?? []
                text[run.range].toileParagraph = style == .body ? nil : style.rawValue
                text[run.range].font = font(style, bold: intent.contains(.stronglyEmphasized),
                                            italic: intent.contains(.emphasized))
            }
        }
    }

    /// What Return does after a line with a marker, the way Notes does it: the next
    /// line gets the same marker (the next number for a numbered list); Return on an
    /// empty item ends the list instead. `newline` is the offset of the "\n" just typed.
    /// Returns where the cursor should go, or nil if nothing changed.
    public static func continueLine(afterNewlineAt newline: Int,
                                    in text: inout AttributedString) -> Int? {
        let plain = String(text.characters)
        guard newline < plain.count else { return nil }
        let before = plain.prefix(newline)
        let lineStart = (before.lastIndex(of: "\n").map { before.distance(from: before.startIndex, to: $0) + 1 }) ?? 0
        let line = plain.dropFirst(lineStart).prefix(newline - lineStart)
        let p = prefix(of: line)
        guard !p.isEmpty else { return nil }

        if p.length == line.count {
            // An empty item: Return ends the list. The marker goes and so does the
            // new line, so the cursor stays where the item was.
            let range = index(text, lineStart)..<index(text, newline + 1)
            text.removeSubrange(range)
            return lineStart
        }
        var next = p
        if next.list == .numbered { next.number = (p.number ?? 0) + 1 }
        let marker = AttributedString(next.text, attributes: markerAttributes(text, at: lineStart + p.length))
        text.insert(marker, at: index(text, newline + 1))
        return newline + 1 + next.text.count
    }

    // MARK: reading the state

    /// What is in force at an offset (the character before an insertion point).
    public static func state(at offset: Int, lineOffset: Int, in text: AttributedString) -> FormatState {
        var state = FormatState()
        let count = text.characters.count
        if count > 0 {
            let at = max(0, min(offset, count - 1))
            let i = index(text, at)
            if let run = text[i..<text.characters.index(after: i)].runs.first {
                let intent = run.inlinePresentationIntent ?? []
                state.bold = intent.contains(.stronglyEmphasized)
                    || String(describing: run.font as Any).lowercased().contains("bold")
                state.italic = intent.contains(.emphasized)
                    || String(describing: run.font as Any).lowercased().contains("italic")
                state.underline = run.underlineStyle != nil
                state.strikethrough = intent.contains(.strikethrough) || run.strikethroughStyle != nil
                state.highlight = run.toileHighlight.flatMap(TextPalette.init(rawValue:))
                state.colour = run.toileColour.flatMap(TextPalette.init(rawValue:))
                state.paragraph = run.toileParagraph.flatMap(ParagraphStyle.init(rawValue:)) ?? .body
                if state.paragraph != .body { state.bold = intent.contains(.stronglyEmphasized) }
            }
        }
        let plain = String(text.characters)
        if let line = lines(in: plain, from: lineOffset, to: lineOffset).first {
            let p = prefix(of: plain.dropFirst(line.lowerBound).prefix(line.count))
            state.list = p.list
            state.quote = p.quote
            state.indent = p.indent
        }
        return state
    }
}

// MARK: - the link between a text block and the panel

/// One per text block. The block fills in how to read and change its text; the panel,
/// the keyboard bar and the menu only ever talk to this.
@MainActor @Observable
public final class TextFormatter: Identifiable {
    public let id = UUID()
    /// Bumped after every change, so the panel redraws.
    public private(set) var revision = 0

    @ObservationIgnored public var read: () -> FormatState = { FormatState() }
    @ObservationIgnored public var perform: (FormatAction) -> Void = { _ in }
    /// Puts the cursor back in the block, when the panel closes.
    @ObservationIgnored public var refocus: () -> Void = {}

    public init() {}

    /// The state as the text block last reported it, after its own change landed.
    /// Reading the block from outside straight after a change can see the text from
    /// before it, so the block hands the panel the answer itself.
    @ObservationIgnored public var reported: FormatState?

    public var state: FormatState {
        _ = revision
        return reported ?? read()
    }

    /// The text block reports what is in force now.
    public func report(_ state: FormatState) {
        reported = state
        changed()
    }

    /// Told after every change, for a panel drawn outside SwiftUI's own windows
    /// (in the keyboard's place), which does not redraw by itself.
    @ObservationIgnored public var didChange: () -> Void = {}

    public func run(_ action: FormatAction) {
        perform(action)
        revision += 1
        didChange()
    }

    /// The text changed (typing, or a button's change landing): redraw the panel.
    public func changed() {
        revision += 1
        didChange()
    }
}

extension FocusedValues {
    /// The text block being typed in, if any.
    @Entry public var textFormatter: TextFormatter?
}
