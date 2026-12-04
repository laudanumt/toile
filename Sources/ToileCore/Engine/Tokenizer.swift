import Foundation

public enum TokenKind: Equatable, Sendable {
    case number, length, identifier, op, lparen, rparen, comma, end
}

public struct Token: Equatable, Sendable {
    public let kind: TokenKind
    public let text: String
    public let value: Double
    init(_ kind: TokenKind, _ text: String, _ value: Double = 0) {
        self.kind = kind; self.text = text; self.value = value
    }
}

/// Turns a formula into tokens. Hand-rolled rather than regex-driven so that the
/// one genuinely ambiguous case stays decidable: `1 1/2"` is a measurement, while
/// `bust/2 - 1/4"` is a subtraction.
public struct Tokenizer {

    /// Longest first, so "inch" is never read as "in" followed by "ch".
    private static let unitNames: [(String, LengthUnit)] = [
        ("inches", .inch), ("inch", .inch),
        ("mm", .mm), ("cm", .cm), ("in", .inch),
        ("m", .m), ("\"", .inch)
    ]

    public static func tokenize(_ source: String) throws -> [Token] {
        let c = Array(source)
        let n = c.count
        var out: [Token] = []
        var i = 0

        func isIdentBody(_ ch: Character) -> Bool { ch.isLetter || ch.isNumber || ch == "_" }

        /// Skips whitespace from `idx` and returns the first non-space position.
        func skipSpace(_ idx: Int) -> Int {
            var k = idx
            while k < n, c[k].isWhitespace { k += 1 }
            return k
        }

        /// Matches a unit name at (or after whitespace from) `idx`.
        /// A unit may not run straight into an identifier, so "2 min(…)" is not "2 m".
        func matchUnit(from idx: Int) -> (unit: LengthUnit, end: Int)? {
            let start = skipSpace(idx)
            guard start < n else { return nil }
            for (name, unit) in unitNames {
                let chars = Array(name)
                guard start + chars.count <= n else { continue }
                var ok = true
                for (offset, ch) in chars.enumerated() {
                    if c[start + offset] != ch { ok = false; break }
                }
                guard ok else { continue }
                let after = start + chars.count
                if after < n, isIdentBody(c[after]) { continue }
                return (unit, after)
            }
            return nil
        }

        func matchDigits(from idx: Int) -> (value: Int, end: Int)? {
            var k = idx
            while k < n, c[k].isNumber { k += 1 }
            guard k > idx, let v = Int(String(c[idx..<k])) else { return nil }
            return (v, k)
        }

        func onlyWhitespaceRemains(from idx: Int) -> Bool { skipSpace(idx) >= n }

        /// " 1/2" — whitespace, then a fraction.
        func matchSpacedFraction(from idx: Int) -> (num: Int, den: Int, end: Int)? {
            guard idx < n, c[idx].isWhitespace else { return nil }
            let p = skipSpace(idx)
            guard let num = matchDigits(from: p) else { return nil }
            var k = skipSpace(num.end)
            guard k < n, c[k] == "/" else { return nil }
            k = skipSpace(k + 1)
            guard let den = matchDigits(from: k) else { return nil }
            return (num.value, den.value, den.end)
        }

        /// "-1/2" — the hyphen form, with no spaces, as in 1-1/2".
        func matchHyphenFraction(from idx: Int) -> (num: Int, den: Int, end: Int)? {
            guard idx < n, c[idx] == "-" else { return nil }
            guard let num = matchDigits(from: idx + 1) else { return nil }
            guard num.end < n, c[num.end] == "/" else { return nil }
            guard let den = matchDigits(from: num.end + 1) else { return nil }
            return (num.value, den.value, den.end)
        }

        /// "/8" — a denominator, used for a bare fraction such as 3/8".
        func matchDenominator(from idx: Int) -> (den: Int, end: Int)? {
            var k = skipSpace(idx)
            guard k < n, c[k] == "/" else { return nil }
            k = skipSpace(k + 1)
            guard let den = matchDigits(from: k) else { return nil }
            return (den.value, den.end)
        }

        while i < n {
            let ch = c[i]

            if ch.isWhitespace { i += 1; continue }

            // [Back width] — a reference whose name has spaces in it
            if ch == "[" {
                guard let close = (i..<n).first(where: { c[$0] == "]" }) else {
                    throw EngineError.unclosedReference
                }
                let name = String(c[(i + 1)..<close]).trimmingCharacters(in: .whitespaces)
                out.append(Token(.identifier, name))
                i = close + 1
                continue
            }

            if ch.isNumber || (ch == "." && i + 1 < n && c[i + 1].isNumber) {
                var j = i
                while j < n, c[j].isNumber || c[j] == "." { j += 1 }
                let wholeText = String(c[i..<j])
                guard let whole = Double(wholeText) else { throw EngineError.unexpectedToken(wholeText) }
                let isPureDigits = !wholeText.contains(".")

                var value = whole
                var k = j
                var tookFraction = false

                if let f = matchSpacedFraction(from: j),
                   matchUnit(from: f.end) != nil || onlyWhitespaceRemains(from: f.end) {
                    guard f.den != 0 else { throw EngineError.zeroDenominator }
                    value = whole + Double(f.num) / Double(f.den)
                    k = f.end; tookFraction = true
                }
                if !tookFraction, let f = matchHyphenFraction(from: j),
                   matchUnit(from: f.end) != nil || onlyWhitespaceRemains(from: f.end) {
                    guard f.den != 0 else { throw EngineError.zeroDenominator }
                    value = whole + Double(f.num) / Double(f.den)
                    k = f.end; tookFraction = true
                }
                // A bare fraction counts only when a unit follows, so `chest/8` stays a division.
                if !tookFraction, isPureDigits, let d = matchDenominator(from: j),
                   matchUnit(from: d.end) != nil {
                    guard d.den != 0 else { throw EngineError.zeroDenominator }
                    value = whole / Double(d.den)
                    k = d.end; tookFraction = true
                }

                if let u = matchUnit(from: k) {
                    out.append(Token(.length, "\(value)\(u.unit.shortName)", value * u.unit.millimetres))
                    i = u.end
                } else {
                    out.append(Token(.number, String(value), value))
                    i = k
                }
                continue
            }

            if ch.isLetter || ch == "_" {
                var j = i
                while j < n, isIdentBody(c[j]) { j += 1 }
                out.append(Token(.identifier, String(c[i..<j])))
                i = j
                continue
            }

            if ch == "(" { out.append(Token(.lparen, "(")); i += 1; continue }
            if ch == ")" { out.append(Token(.rparen, ")")); i += 1; continue }
            if ch == "," { out.append(Token(.comma, ",")); i += 1; continue }

            // Two-character operators before one-character ones.
            if i + 1 < n {
                let pair = String([ch, c[i + 1]])
                if ["<=", ">=", "==", "!="].contains(pair) {
                    out.append(Token(.op, pair)); i += 2; continue
                }
            }
            if "+-*/^<>".contains(ch) {
                out.append(Token(.op, String(ch))); i += 1; continue
            }

            throw EngineError.unexpectedCharacter(ch)
        }

        out.append(Token(.end, ""))
        return out
    }
}
