import Foundation

/// Building a formula by tapping rather than typing, the way a spreadsheet does.
///
/// The view owns the text and the cursor; this owns the rules about what a piece
/// looks like once it lands in the text, so they can be tested without a screen.
public enum FormulaEditing {

    /// A row's name as a formula writes it: in brackets only when it needs them.
    /// A one-word name reads better bare, which is also how people type it.
    public static func reference(to label: String) -> String {
        let name = label.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return "" }
        let plain = name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
        let startsWell = name.first.map { $0.isLetter || $0 == "_" } ?? false
        return plain && startsWell ? name : "[\(name)]"
    }

    /// Whether one row may be named in another's formula. A row cannot be built
    /// from itself; longer loops are caught when the sheet is solved, and say so.
    public static func canReference(_ target: SheetRow, from row: SheetRow) -> Bool {
        target.id != row.id
    }

    /// Puts `piece` in at the cursor, with the spaces that keep the formula
    /// readable, and returns where the cursor goes next.
    ///
    /// Spacing is the only judgement here: an operator wants air around it, a name
    /// or a number wants air only where it would otherwise run into what is already
    /// there, and a closing bracket wants none.
    public static func insert(_ piece: String, into text: String, at cursor: Int)
        -> (text: String, cursor: Int) {
        guard !piece.isEmpty else { return (text, cursor) }
        let at = min(max(cursor, 0), text.count)
        let index = text.index(text.startIndex, offsetBy: at)
        let before = String(text[..<index])
        let after = String(text[index...])

        let lead = needsSpace(between: before.last, and: piece.first) ? " " : ""
        let trail = needsSpace(between: piece.last, and: after.first?.isWhitespace == true ? nil : after.first) ? " " : ""
        let inserted = lead + piece + trail
        // The cursor sits after the piece, before any space added for what follows.
        return (before + inserted + after, at + lead.count + piece.count)
    }

    /// One character back, as the bar's own delete key.
    public static func backspace(_ text: String, at cursor: Int) -> (text: String, cursor: Int) {
        let at = min(max(cursor, 0), text.count)
        guard at > 0 else { return (text, at) }
        var out = text
        let index = out.index(out.startIndex, offsetBy: at - 1)
        out.remove(at: index)
        return (out, at - 1)
    }

    /// Two characters that would read as one word, or as a run of signs, need a
    /// space between them.
    static func needsSpace(between left: Character?, and right: Character?) -> Bool {
        guard let left, let right else { return false }
        if left.isWhitespace || right.isWhitespace { return false }
        if right == ")" || right == "]" || right == "\"" || right == "," { return false }
        if left == "(" || left == "[" { return false }
        return true
    }

    /// The signs the tapping bar offers, as they are shown and as they are written.
    public static let operators: [(shown: String, inserted: String, name: String)] = [
        ("+", "+", "plus"),
        ("\u{2212}", "-", "minus"),
        ("\u{00D7}", "*", "times"),
        ("\u{00F7}", "/", "divided by"),
        ("(", "(", "open bracket"),
        (")", ")", "close bracket"),
        ("\"", "\"", "inches")
    ]
}
