import Foundation

/// Showing a formula the way the person wrote the sheet, not the way the engine stores it.
///
/// Rows are stored under stable keys (`ah_front`) so renaming a row cannot break a
/// formula that refers to it. But a reader should never meet those keys: they see
/// "Front armhole" in the row, so the formula has to say "Front armhole" too.
public enum FormulaDisplay {

    /// Rewrites a stored formula into something readable: keys become row labels,
    /// and the operators become the signs used on paper.
    public static func humanReadable(_ formula: String, in sheet: MeasurementSheet) -> String {
        guard let tokens = try? Tokenizer.tokenize(formula) else { return formula }

        let labels: [String: String] = Dictionary(
            sheet.rows.map { ($0.key.lowercased(), $0.label) },
            uniquingKeysWith: { a, _ in a })

        var out = ""
        var previous: Token?

        for token in tokens where token.kind != .end {
            let piece: String
            switch token.kind {
            case .identifier:
                piece = labels[token.text.lowercased()] ?? token.text
            case .op:
                piece = symbol(for: token.text)
            case .number:
                piece = trimmedNumber(token.value)
            case .length:
                piece = token.text
            case .lparen:  piece = "("
            case .rparen:  piece = ")"
            case .comma:   piece = ","
            case .end:     continue
            }

            if needsSpace(before: token, after: previous) { out += " " }
            out += piece
            previous = token
        }
        return out
    }

    /// Whether a formula mentions anything the sheet does not have, so the editor can
    /// say so rather than showing a half-translated line.
    public static func unresolvedNames(_ formula: String, in sheet: MeasurementSheet) -> [String] {
        guard let expression = try? Parser.parse(formula) else { return [] }
        return expression.references.filter { sheet.resolveName($0) == nil }.sorted()
    }

    private static func symbol(for op: String) -> String {
        switch op {
        case "*":  return "\u{00D7}"      // ×
        case "/":  return "\u{00F7}"      // ÷
        case "-":  return "\u{2212}"      // a true minus, not a hyphen
        case "<=": return "\u{2264}"
        case ">=": return "\u{2265}"
        case "!=": return "\u{2260}"
        default:   return op
        }
    }

    private static func trimmedNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1e15 { return String(Int(value)) }
        var text = String(format: "%.6f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// Spacing that reads like arithmetic: around operators, but not after an opening
    /// bracket or before a closing one.
    private static func needsSpace(before token: Token, after previous: Token?) -> Bool {
        guard let previous else { return false }
        if token.kind == .rparen || token.kind == .comma { return false }
        if previous.kind == .lparen { return false }
        if previous.kind == .comma { return true }
        if token.kind == .lparen {
            // A function's bracket hugs its name; a grouping bracket does not.
            return previous.kind != .identifier
        }
        return true
    }
}
