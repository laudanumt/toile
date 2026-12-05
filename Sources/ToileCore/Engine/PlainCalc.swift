import Foundation
import SwiftUI

/// Working out the steps written in a handout's own words.
///
/// A line that ends with "=" is a calculation: "Take half of front armhole and add
/// two inches =". The words are turned into a formula the measurement engine
/// already understands, the names are looked up in the page's measurement blocks,
/// and the answer is written after the "=", followed by the working in grey
/// ("5″ ÷ 2 + 2″") so you can see which numbers it used. The measurement names it
/// recognised are tinted and the math words it followed are underlined: a word
/// with no marking was not part of the sum.
///
/// Steps are read in order, the way a pattern instruction is read aloud: "half of
/// front armhole and add two inches" is (front armhole ÷ 2) + 2″, not front armhole
/// ÷ (2 + 2″).
public struct PlainCalc: Sendable {

    /// Everything the page knows: each measurement by its lower-cased label, key
    /// and "standard:<id>", already solved.
    public let values: [String: Value]
    /// The names to look for in a sentence, as they appear on the page.
    public let names: [String]
    public let unit: LengthUnit
    public let precision: FractionPrecision

    public init(values: [String: Value], names: [String],
                unit: LengthUnit = .inch, precision: FractionPrecision = .eighth) {
        self.values = values
        self.names = names
        self.unit = unit
        self.precision = precision
    }

    /// The calculator for a page: every measurement block on it, plus whatever the
    /// project shares.
    public static func forPage(sheets: [MeasurementSheet],
                               external: [String: Value] = [:]) -> PlainCalc {
        var values = external
        // A shared sheet's measurements can be written by name too.
        var names: [String] = external.keys.filter { !$0.contains(":") }
        for sheet in sheets {
            let solution = sheet.solve(external: external)
            for row in sheet.rows {
                guard let value = solution.values[row.key] else { continue }
                values[row.label.trimmingCharacters(in: .whitespaces).lowercased()] = value
                values[row.key.lowercased()] = value
                if let standard = row.standardID { values["standard:" + standard] = value }
                names.append(row.label)
            }
        }
        let first = sheets.first
        return PlainCalc(values: values, names: names,
                         unit: first?.displayUnit ?? .inch,
                         precision: first?.precision ?? .eighth)
    }

    /// A fingerprint of what the answers depend on, so a page can tell when to work
    /// them out again.
    public var signature: String {
        values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.n)" }.joined(separator: ";")
            + "|\(unit.rawValue)"
    }

    // MARK: - one line

    /// What a line ending in "=" comes to.
    public enum Outcome: Equatable, Sendable {
        /// The answer, and the sum that gave it with the real numbers in: "5″ ÷ 2 + 2″".
        case answer(String, working: String)
        /// A word it could not place, usually a measurement that is not on the page.
        case unknown(String)
        /// Unfinished, like "half of =".
        case unreadable

        /// What goes after the "=".
        public var note: String {
            switch self {
            case .answer(let a, let w): return a + PlainCalc.workingGap + w
            case .unknown(let word): return "? can't find \"\(word)\""
            case .unreadable: return "? can't read this"
            }
        }
    }

    /// Space between the answer and its grey working.
    static let workingGap = "\u{2003}"

    /// Nil when the line is not a calculation at all: no "=", or nothing before it.
    public func evaluate(_ line: String) -> Outcome? {
        // A list bullet, a quote bar or an indent is layout, not part of the sum.
        let line = TextFormatting.content(of: line)
        guard let equals = line.lastIndex(of: "=") else { return nil }
        let before = Self.stripListMarker(String(line[..<equals]))
        guard before.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }

        switch build(from: before) {
        case .unknown(let word): return .unknown(word)
        case .unreadable: return .unreadable
        case .ok(let formula, let shown):
            let row = SheetRow(key: "answer", label: "answer", formula: formula, kind: .length)
            let sheet = MeasurementSheet(rows: [row], displayUnit: unit, precision: precision)
            let solution = sheet.solve(external: values)
            guard solution.values["answer"] != nil else { return .unreadable }
            return .answer(sheet.displayText(for: "answer", in: solution),
                           working: working(shown))
        }
    }

    /// The answer alone, or nil — for anything that only needs the number.
    public func answer(for line: String) -> String? {
        if case .answer(let a, _) = evaluate(line) { return a }
        return nil
    }

    /// The formula a sentence means, for the measurement engine.
    public func formula(for line: String) -> String? {
        guard let equals = line.lastIndex(of: "=") else { return nil }
        if case .ok(let f, _) = build(from: Self.stripListMarker(String(line[..<equals]))) { return f }
        return nil
    }

    /// The sum with every measurement name replaced by its number.
    private func working(_ shown: String) -> String {
        var out = shown
        while let open = out.range(of: "⟦"), let close = out.range(of: "⟧", range: open.upperBound..<out.endIndex) {
            let name = String(out[open.upperBound..<close.lowerBound])
            let value = values[name]
                ?? StandardMeasurements.find(name).flatMap { values["standard:" + $0.id] }
            let text = value.map { ToileFormatter.display($0, unit: unit, precision: precision) } ?? name
            out.replaceSubrange(open.lowerBound..<close.upperBound, with: text)
        }
        return out
    }

    // MARK: - writing answers into text

    /// Every line ending in "=" (or in "=" and a note this calculator wrote before)
    /// gets its answer and working written after it, and the words it understood
    /// marked. Text after "=" that is not one of its notes is the writer's own and
    /// is left alone, so "= see page 4" is safe.
    public func fill(_ text: inout AttributedString) {
        text = Self.stripStyling(text)
        let plain = String(text.characters)
        var tails: [(Range<Int>, AttributedString)] = []
        var offset = 0
        for line in plain.split(separator: "\n", omittingEmptySubsequences: false) {
            defer { offset += line.count + 1 }
            let lineText = String(line)
            guard let equals = lineText.lastIndex(of: "=") else { continue }
            let after = String(lineText[lineText.index(after: equals)...])
            guard Self.isOwnNote(after), let outcome = evaluate(lineText) else { continue }

            let equalsOffset = offset + lineText.distance(from: lineText.startIndex, to: equals)
            // The note takes the look of the "=" it follows.
            let equalsIndex = text.characters.index(text.startIndex, offsetBy: equalsOffset)
            let base = text[equalsIndex..<text.characters.index(after: equalsIndex)].runs.first?.attributes ?? AttributeContainer()

            var tail = AttributedString(" ")
            tail.mergeAttributes(base)
            switch outcome {
            case .answer(let answer, let working):
                var a = AttributedString(answer + Self.workingGap)
                a.mergeAttributes(base)
                var w = AttributedString(working)
                w.mergeAttributes(base)
                w.foregroundColor = .secondary
                tail += a + w
                mark(line: lineText, at: offset, in: &text)
            case .unknown, .unreadable:
                var n = AttributedString(outcome.note)
                n.mergeAttributes(base)
                n.foregroundColor = .secondary
                tail += n
            }
            tails.append(((equalsOffset + 1)..<(offset + line.count), tail))
        }
        // Last first, so earlier positions stay where they were.
        for (range, tail) in tails.reversed() {
            let lower = text.characters.index(text.startIndex, offsetBy: range.lowerBound)
            let upper = text.characters.index(text.startIndex, offsetBy: range.upperBound)
            text.replaceSubrange(lower..<upper, with: tail)
        }
    }

    /// Plain-text version, for tests and anything without formatting.
    public func fill(_ plain: String) -> String {
        var text = AttributedString(plain)
        fill(&text)
        return String(text.characters)
    }

    /// The marking this calculator adds, taken off again: what is saved is the
    /// writer's own formatting, never the highlighting, which is redrawn from the
    /// words each time.
    public static func stripStyling(_ text: AttributedString) -> AttributedString {
        var out = text
        for run in out.runs {
            let range = run.range
            if let line = run.underlineStyle, line != .single { out[range].underlineStyle = nil }
        }
        // The calculator's colours go; the writer's own highlight and text colour,
        // kept as Toile's keys, are drawn back on.
        return TextFormatting.render(out)
    }

    /// Something this calculator could have written: empty, an answer and its
    /// working, or one of its "?" notes. Anything else is the writer's own words.
    static func isOwnNote(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return true }
        if t == "? can't read this" { return true }
        if t.hasPrefix("? can't find \""), t.hasSuffix("\""), t.count > 15 { return true }
        let allowed = CharacterSet(charactersIn: "0123456789.,- ½¼¾⅛⅜⅝⅞⅓⅔⁄/\"″cminyesno÷×+()%\u{2003}")
        return t.unicodeScalars.allSatisfy { allowed.contains($0) } && t.rangeOfCharacter(from: .decimalDigits) != nil
    }

    // MARK: - marking what it understood

    /// Where the names and the math words are in a line, so they can be marked.
    func marks(in line: String) -> (names: [Range<String.Index>], math: [Range<String.Index>]) {
        guard let equals = line.lastIndex(of: "=") else { return ([], []) }
        let scope = String(line[..<equals])
        let lower = scope.lowercased()

        // Each name as written on the page and in its short form: "back armhole"
        // and "back ah".
        var variants = Set<String>()
        for name in names {
            let n = name.lowercased().trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty else { continue }
            variants.insert(n)
            for pair in StandardMeasurements.abbreviations where n.contains(pair.long) {
                variants.insert(n.replacingOccurrences(of: pair.long, with: pair.short))
            }
        }
        var taken: [Range<Int>] = []
        var nameRanges: [Range<String.Index>] = []
        for v in variants.sorted(by: { $0.count > $1.count }) {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: v) + "\\b"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for m in regex.matches(in: lower, range: NSRange(lower.startIndex..., in: lower)) {
                let r = m.range.location..<(m.range.location + m.range.length)
                guard !taken.contains(where: { $0.overlaps(r) }),
                      let range = Range(m.range, in: scope) else { continue }
                taken.append(r)
                nameRanges.append(range)
            }
        }
        var mathRanges: [Range<String.Index>] = []
        for m in FormulaLanguage.mathWords.matches(in: scope, range: NSRange(scope.startIndex..., in: scope)) {
            let r = m.range.location..<(m.range.location + m.range.length)
            guard !taken.contains(where: { $0.overlaps(r) }), let range = Range(m.range, in: scope) else { continue }
            mathRanges.append(range)
        }
        // Ranges were found in `scope`, a copy of the start of `line`: same characters,
        // so carry them over by distance.
        func carry(_ r: Range<String.Index>) -> Range<String.Index> {
            let a = line.index(line.startIndex, offsetBy: scope.distance(from: scope.startIndex, to: r.lowerBound))
            let b = line.index(a, offsetBy: scope.distance(from: r.lowerBound, to: r.upperBound))
            return a..<b
        }
        return (nameRanges.map(carry), mathRanges.map(carry))
    }

    private func mark(line: String, at offset: Int, in text: inout AttributedString) {
        let found = marks(in: line)
        func range(_ r: Range<String.Index>) -> Range<AttributedString.Index> {
            let a = text.characters.index(text.startIndex, offsetBy: offset + line.distance(from: line.startIndex, to: r.lowerBound))
            let b = text.characters.index(a, offsetBy: line.distance(from: r.lowerBound, to: r.upperBound))
            return a..<b
        }
        for r in found.names {
            let target = range(r)
            text[target].backgroundColor = Color.accentColor.opacity(0.14)
            text[target].foregroundColor = Color.accentColor
        }
        for r in found.math {
            text[range(r)].underlineStyle = Text.LineStyle(pattern: .dot, color: .secondary)
        }
    }

    // MARK: - reading the words

    private typealias Built = FormulaLanguage.Reading

    /// The sentence, read in the one language both a handout line and a formula
    /// field use. The vocabulary lives in FormulaLanguage, not here.
    private func build(from sentence: String) -> Built {
        FormulaLanguage.read(sentence, names: names)
    }

    static func stripListMarker(_ s: String) -> String {
        s.replacingOccurrences(of: "^\\s*(\\d+[.)]|[-•*])\\s+", with: "", options: .regularExpression)
    }

}
