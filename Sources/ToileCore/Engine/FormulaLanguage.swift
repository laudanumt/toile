import Foundation

/// The one language Toile reads sums in.
///
/// Toile used to have two calculators that disagreed. A text block understood
/// "half of front armhole divided by 3", while a measurement row's formula field
/// understood only `[front armhole] / 3` and answered "Unexpected “armhole”" to
/// anything written in words. The vocabulary lives here now, once, and both sides
/// read it: `PlainCalc` for lines in a handout, and `MeasurementSheet` for a row's
/// formula.
///
/// Words become the symbols the parser already knows, so nothing downstream had to
/// learn English: "half of front armhole" is handed on as `([front armhole] / 2)`.
public enum FormulaLanguage {

    // MARK: - what a sentence came to

    public enum Reading: Equatable, Sendable {
        /// The formula for the engine, and the same sum written as a person would
        /// read it, with the names still in place.
        case ok(formula: String, shown: String)
        /// A word it could not place: usually a measurement that is not on the page.
        case unknown(String)
        /// Unfinished, like "half of".
        case unreadable
    }

    /// What a formula field's text should be handed to the parser as.
    public enum Normalised: Equatable, Sendable {
        /// Already a formula the parser reads, with every name known: left alone.
        case unchanged
        /// Written in words, and this is the same sum in symbols.
        case rewritten(String)
        /// A name that is not on the sheet, with the closest row if there is one.
        case unknownName(String, nearest: String?)
        /// Neither a formula nor a sentence this understands.
        case unreadable
    }

    // MARK: - a formula field

    /// Reads what was typed into a formula field.
    ///
    /// Symbols come first: anything that already parses, and whose names all exist,
    /// is handed on untouched, so every formula written before this existed behaves
    /// exactly as it did. Only when that fails are the words read.
    ///
    /// - Parameters:
    ///   - names: every name that may be written, as it appears on screen.
    ///   - resolves: whether a name the parser found is one this sheet can answer.
    public static func normalise(_ source: String,
                                 names: [String],
                                 resolves: (String) -> Bool) -> Normalised {
        let trimmed = source.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .unchanged }

        if let expr = try? Parser.parse(trimmed), expr.references.allSatisfy(resolves) {
            return .unchanged
        }

        switch read(trimmed, names: names) {
        case .ok(let formula, _):
            return .rewritten(formula)
        case .unknown(let word):
            // Only words can be a missing row name. Anything with a bracket or a
            // digit in it is a broken formula, and its own error says more.
            guard looksLikeAName(word) else { return .unreadable }
            return .unknownName(word, nearest: nearest(to: word, in: names))
        case .unreadable:
            return .unreadable
        }
    }

    /// A name a person could have meant to type, rather than a stray symbol.
    static func looksLikeAName(_ word: String) -> Bool {
        let t = word.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return false }
        return t.allSatisfy { $0.isLetter || $0.isWhitespace || $0 == "_" || $0 == "-" }
    }

    /// The closest row name to something that was not found, when one is close
    /// enough to be worth offering.
    static func nearest(to word: String, in names: [String]) -> String? {
        let needle = word.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return nil }
        var best: (name: String, score: Int)?
        for name in names {
            let candidate = name.trimmingCharacters(in: .whitespaces)
            let lower = candidate.lowercased()
            guard !lower.isEmpty else { continue }
            let score: Int
            if lower.contains(needle) || needle.contains(lower) {
                score = 0
            } else {
                let d = distance(needle, lower)
                // A third of the longer word may differ, up to three letters.
                guard d <= min(3, max(needle.count, lower.count) / 3) else { continue }
                score = d
            }
            if best == nil || score < best!.score { best = (candidate, score) }
        }
        return best?.name
    }

    /// Levenshtein distance, for "did you mean".
    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var previous = Array(0...y.count)
        var current = previous
        for i in 1...x.count {
            current[0] = i
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = current
        }
        return previous[y.count]
    }

    // MARK: - reading a sentence

    /// Turns a sentence into a formula, reading left to right the way a pattern
    /// instruction is read aloud.
    public static func read(_ sentence: String, names: [String]) -> Reading {
        var text = normaliseSymbols(sentence).lowercased()
        text = bracketsToNames(text)
        text = StandardMeasurements.expand(text)
        text = substituteNames(in: text, names: names)
        text = wordsToNumbers(text)
        return build(from: tokens(text))
    }

    // MARK: - names

    /// `[Front armhole]`, as the formula field has always allowed, read as the name
    /// it is, so a formula may mix the two ways of writing: "half of [front armhole]".
    static func bracketsToNames(_ text: String) -> String {
        var out = ""
        var i = text.startIndex
        while i < text.endIndex {
            guard text[i] == "[", let close = text[i...].firstIndex(of: "]") else {
                out.append(text[i]); i = text.index(after: i); continue
            }
            let name = text[text.index(after: i)..<close].trimmingCharacters(in: .whitespaces)
            out += "\u{27E6}\(name)\u{27E7}"
            i = text.index(after: close)
        }
        return out
    }

    /// Wraps every name the page knows in markers, longest first, so "back armhole"
    /// is never read as "armhole".
    static func substituteNames(in text: String, names: [String]) -> String {
        var out = text
        let candidates = Set(names.flatMap { name -> [String] in
            let lower = name.lowercased().trimmingCharacters(in: .whitespaces)
            return [lower, StandardMeasurements.expand(lower)]
        }).sorted { $0.count > $1.count }
        for name in candidates where !name.isEmpty {
            let pattern = "(?<!\u{27E6})\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b(?!\u{27E7})"
            out = out.replacingOccurrences(of: pattern, with: "\u{27E6}\(name)\u{27E7}", options: .regularExpression)
        }
        return out
    }

    // MARK: - numbers and signs

    static func normaliseSymbols(_ s: String) -> String {
        var t = s
        let glyphs = ["½": " 1/2", "¼": " 1/4", "¾": " 3/4", "⅛": " 1/8", "⅜": " 3/8",
                      "⅝": " 5/8", "⅞": " 7/8", "⅓": " 1/3", "⅔": " 2/3",
                      "″": "\"", "”": "\"", "“": "\"", "×": "*", "÷": "/", "−": "-"]
        for (k, v) in glyphs { t = t.replacingOccurrences(of: k, with: v) }
        return t
    }

    static let smallNumbers: [String: Double] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
        "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
        "eighteen": 18, "nineteen": 19, "twenty": 20
    ]

    static func wordsToNumbers(_ s: String) -> String {
        var t = " " + s + " "
        // "one and a half" before "one", so the half is not lost.
        for (word, value) in smallNumbers {
            t = t.replacingOccurrences(of: " \(word) and a half ", with: " \(fmt(value + 0.5)) ")
        }
        t = t.replacingOccurrences(of: " a half inch", with: " 0.5 inch")
        t = t.replacingOccurrences(of: " half an inch", with: " 0.5 inch")
        t = t.replacingOccurrences(of: " a quarter inch", with: " 0.25 inch")
        for (word, value) in smallNumbers {
            t = t.replacingOccurrences(of: " \(word) ", with: " \(fmt(value)) ")
        }
        // "1 1/2" → 1.5, and a lone "1/2" → 0.5.
        if let regex = try? NSRegularExpression(pattern: "(\\d+)\\s+(\\d+)/(\\d+)") {
            while let m = regex.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let w = Range(m.range(at: 1), in: t), let a = Range(m.range(at: 2), in: t),
                  let b = Range(m.range(at: 3), in: t), let whole = Range(m.range, in: t),
                  let d = Double(t[b]), d != 0 {
                t.replaceSubrange(whole, with: fmt(Double(t[w])! + Double(t[a])! / d))
            }
        }
        if let regex = try? NSRegularExpression(pattern: "(?<![\\d.])(\\d+)/(\\d+)") {
            while let m = regex.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let a = Range(m.range(at: 1), in: t), let b = Range(m.range(at: 2), in: t),
                  let whole = Range(m.range, in: t), let d = Double(t[b]), d != 0 {
                t.replaceSubrange(whole, with: fmt(Double(t[a])! / d))
            }
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(v)
    }

    /// Splits into words, keeping names, numbers, units and signs as single tokens.
    static func tokens(_ s: String) -> [String] {
        var out: [String] = []
        var current = ""
        var inName = false
        for ch in s {
            if ch == "\u{27E6}" { if !current.isEmpty { out.append(current) }; current = "\u{27E6}"; inName = true; continue }
            if ch == "\u{27E7}" { current.append(ch); out.append(current); current = ""; inName = false; continue }
            if inName { current.append(ch); continue }
            if ch.isWhitespace || ch == "," || ch == ":" || ch == ";" || (ch == "." && !(current.last?.isNumber ?? false)) {
                if !current.isEmpty { out.append(current); current = "" }
            } else if "+-*/\"%()".contains(ch) {
                if !current.isEmpty { out.append(current); current = "" }
                out.append(String(ch))
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    // MARK: - the vocabulary

    enum Op: String {
        case add = "+", subtract = "-", multiply = "*", divide = "/"
        var shown: String {
            switch self { case .add: "+"; case .subtract: "−"; case .multiply: "×"; case .divide: "÷" }
        }
        var isAddOrSubtract: Bool { self == .add || self == .subtract }
    }

    /// Words that carry no arithmetic: skipped wherever they appear.
    static let fillers: Set<String> = [
        "take", "then", "and", "the", "a", "an", "it", "that", "result", "get", "is", "equals",
        "equal", "measurement", "measure", "your", "this", "value", "number", "find",
        "calculate", "work", "out"
    ]

    /// Every word that means something, so an unknown word can be told apart from a
    /// word this simply skips.
    static let keywords: Set<String> = [
        "half", "third", "quarter", "fourth", "twice", "double", "add", "plus", "+", "adding",
        "subtract", "minus", "less", "-", "remove", "subtracting", "deduct", "away", "times",
        "*", "x", "multiplied", "multiply", "divided", "divide", "/", "over", "split",
        "of", "by", "to", "from", "with", "into"
    ]

    /// Where the math words are in a sentence, so a handout can underline the ones
    /// it followed. Built from the same vocabulary the reader uses, so a word can
    /// never be understood and left unmarked, or marked and not understood.
    static let mathWords: NSRegularExpression = {
        let number = "(?:\\d+(?:\\.\\d+)?(?:\\s+\\d+/\\d+)?[½¼¾⅛⅜⅝⅞⅓⅔]?|\\d+/\\d+|[½¼¾⅛⅜⅝⅞⅓⅔]|"
            + smallNumbers.keys.sorted().joined(separator: "|") + ")(?:\\s+and\\s+a\\s+half)?"
        let unit = "(?:\\s*(?:inches|inch|in|cm|mm|\"|″|%))?"
        // The spoken forms, longest first so "divided by" wins over "divided".
        let verbs = ["take\\s+away", "multiplied\\s+by", "multiply\\s+by", "divided\\s+by",
                     "divide\\s+by", "split\\s+into", "adding", "subtracting",
                     "add", "plus", "subtract", "minus", "less", "remove", "deduct",
                     "times", "divided", "divide", "over"].joined(separator: "|")
        let pattern = "\\b(?:(?:a\\s+)?(?:half|third|quarter|fourth)(?:\\s+of)?|(?:twice|double)(?:\\s+of)?|(?:\(verbs))(?:\\s+\(number)\(unit))?)(?![\\w])"
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    // MARK: - left to right

    /// Reads the words in order, applying each step to what came before. Builds the
    /// formula for the engine and, alongside it, the sum as a person would write it,
    /// with brackets only where reading in order needs them.
    static func build(from tokens: [String]) -> Reading {
        var expr: String?
        var shown = ""
        var shownHasAddSubtract = false
        var pendingOp: Op?
        var pendingScale: (Op, String)?        // "half of" → (÷, 2)
        var deferred: (Op, String, String)?    // "add 2 to X" / "subtract 2 from X"
        var i = 0

        func term(at index: Int) -> (formula: String, shown: String, next: Int)? {
            guard index < tokens.count else { return nil }
            let tok = tokens[index]
            if tok.hasPrefix("\u{27E6}") && tok.hasSuffix("\u{27E7}") {
                return ("[" + tok.dropFirst().dropLast() + "]", tok, index + 1)
            }
            guard Double(tok) != nil else { return nil }
            var next = index + 1
            if next < tokens.count {
                switch tokens[next] {
                case "inch", "inches", "in", "\"": next += 1; return (tok + "in", tok + "\"", next)
                case "cm", "centimetre", "centimetres", "centimeter", "centimeters": next += 1; return (tok + "cm", tok + " cm", next)
                case "mm", "millimetre", "millimetres", "millimeter", "millimeters": next += 1; return (tok + "mm", tok + " mm", next)
                case "%": return ("(\(tok)/100)", tok + "%", next + 1)
                default: break
                }
            }
            return (tok, tok, next)
        }

        func combine(_ op: Op, _ formula: String, _ display: String) {
            expr = "(\(expr!)) \(op.rawValue) \(formula)"
            if !op.isAddOrSubtract && shownHasAddSubtract { shown = "(\(shown))" }
            shown += " \(op.shown) \(display)"
            shownHasAddSubtract = op.isAddOrSubtract
        }

        func apply(_ formula: String, _ display: String) {
            var f = formula, d = display
            if let (op, n) = pendingScale { f = "(\(f) \(op.rawValue) \(n))"; d = "\(d) \(op.shown) \(n)"; pendingScale = nil }
            if expr == nil {
                expr = f; shown = d; shownHasAddSubtract = false
            } else {
                combine(pendingOp ?? .multiply, f, d)
                pendingOp = nil
            }
        }

        while i < tokens.count {
            let tok = tokens[i]
            let next = i + 1 < tokens.count ? tokens[i + 1] : ""

            // Scales that apply to the next thing: "half of", "a third of", "twice".
            if tok == "half" { pendingScale = (.divide, "2"); i += (next == "of" ? 2 : 1); continue }
            if tok == "third" { pendingScale = (.divide, "3"); i += (next == "of" ? 2 : 1); continue }
            if tok == "quarter" || tok == "fourth" { pendingScale = (.divide, "4"); i += (next == "of" ? 2 : 1); continue }
            if tok == "twice" || tok == "double" { pendingScale = (.multiply, "2"); i += (next == "of" ? 2 : 1); continue }

            switch tok {
            case "add", "plus", "+", "adding":
                if expr == nil, let t = term(at: i + 1), t.next < tokens.count, tokens[t.next] == "to" {
                    deferred = (.add, t.formula, t.shown); i = t.next + 1; continue
                }
                pendingOp = .add; i += 1; continue
            case "subtract", "minus", "less", "-", "remove", "subtracting", "deduct":
                if expr == nil, let t = term(at: i + 1), t.next < tokens.count, tokens[t.next] == "from" {
                    deferred = (.subtract, t.formula, t.shown); i = t.next + 1; continue
                }
                pendingOp = .subtract; i += 1; continue
            case "away":
                pendingOp = .subtract; i += 1; continue
            case "times", "*", "x", "multiplied", "multiply":
                pendingOp = .multiply; i += (next == "by" ? 2 : 1); continue
            case "divided", "divide", "/", "over", "split":
                pendingOp = .divide; i += (next == "by" || next == "into" ? 2 : 1); continue
            case "of", "by", "to", "from", "with", "into":
                i += 1; continue
            default: break
            }
            if fillers.contains(tok) { i += 1; continue }

            if let t = term(at: i) {
                // "3 times front armhole", the multiplier written first.
                if !tok.hasPrefix("\u{27E6}"), t.next < tokens.count, tokens[t.next] == "times", expr == nil, pendingScale == nil {
                    pendingScale = (.multiply, t.formula); i = t.next + 1; continue
                }
                apply(t.formula, t.shown)
                if let (op, f, d) = deferred, expr != nil { combine(op, f, d); deferred = nil }
                i = t.next
                continue
            }
            // A word it does not know: say which, rather than give a wrong answer.
            var unknown: [String] = []
            while i < tokens.count, !keywords.contains(tokens[i]), !fillers.contains(tokens[i]),
                  term(at: i) == nil {
                unknown.append(tokens[i]); i += 1
            }
            return .unknown(unknown.joined(separator: " "))
        }
        guard let expr, pendingOp == nil, pendingScale == nil, deferred == nil else { return .unreadable }
        return .ok(formula: expr, shown: shown)
    }
}
