import Foundation

/// How an inch value is rounded for display. Pattern drafting works in eighths and
/// sixteenths, not decimals, so a value is snapped to a tick and shown as a fraction.
public enum FractionPrecision: Int, Codable, CaseIterable, Sendable {
    case half = 2, quarter = 4, eighth = 8, sixteenth = 16, thirtysecond = 32

    public var label: String {
        switch self {
        case .half: return "1/2"
        case .quarter: return "1/4"
        case .eighth: return "1/8"
        case .sixteenth: return "1/16"
        case .thirtysecond: return "1/32"
        }
    }
}

public struct ToileFormatter {

    /// Single-character fractions, used where one exists so "1½" reads as it would on paper.
    private static let vulgar: [Int: [Int: String]] = [
        2:  [1: "\u{00BD}"],
        3:  [1: "\u{2153}", 2: "\u{2154}"],
        4:  [1: "\u{00BC}", 3: "\u{00BE}"],
        8:  [1: "\u{215B}", 3: "\u{215C}", 5: "\u{215D}", 7: "\u{215E}"]
    ]

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var a = abs(a), b = abs(b)
        while b != 0 { (a, b) = (b, a % b) }
        return a == 0 ? 1 : a
    }

    /// Formats millimetres as inches with a fraction: 38.1 -> 1½"
    public static func inches(_ mm: Double,
                              precision: FractionPrecision = .eighth,
                              useVulgarFractions: Bool = true) -> String {
        let denom = precision.rawValue
        let signed = mm / millimetresPerInch
        let sign = signed < 0 ? "-" : ""
        let inches = abs(signed)

        let ticks = Int((inches * Double(denom)).rounded())
        var whole = ticks / denom
        let rem = ticks % denom

        if rem == 0 { return "\(sign)\(whole)\"" }

        let g = gcd(rem, denom)
        let num = rem / g
        let den = denom / g

        if useVulgarFractions, let glyph = vulgar[den]?[num] {
            return whole == 0 ? "\(sign)\(glyph)\"" : "\(sign)\(whole)\(glyph)\""
        }
        let fraction = "\(num)/\(den)"
        if whole == 0 { return "\(sign)\(fraction)\"" }
        // A space keeps "1 3/16" from reading as the number 13/16.
        return "\(sign)\(whole) \(fraction)\""
    }

    /// Formats millimetres in a metric unit, trimming pointless zeroes: 225 -> "22.5 cm"
    public static func metric(_ mm: Double, unit: LengthUnit, places: Int = 1) -> String {
        let v = mm / unit.millimetres
        var s = String(format: "%.\(places)f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        if s == "-0" { s = "0" }
        return "\(s) \(unit.shortName)"
    }

    /// Formats a plain number without trailing zeroes.
    public static func plain(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1e15 { return String(Int(v)) }
        var s = String(format: "%.6f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// Formats any value for display in the chosen unit.
    public static func display(_ value: Value,
                               unit: LengthUnit,
                               precision: FractionPrecision = .eighth,
                               useVulgarFractions: Bool = true) -> String {
        switch value.kind {
        case .boolean: return value.isTrue ? "yes" : "no"
        case .scalar:  return plain(value.n)
        case .length:
            return unit.isImperial
                ? inches(value.n, precision: precision, useVulgarFractions: useVulgarFractions)
                : metric(value.n, unit: unit)
        }
    }

    /// Parses what a person types into an input cell: "22.5", "1 1/2", "3/8", "96cm".
    /// Bare numbers are read in `unit`. Returns millimetres.
    public static func parseInput(_ text: String, unit: LengthUnit) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        // Let the engine handle anything with a unit, a fraction or arithmetic.
        if let node = try? Parser.parse(trimmed),
           let v = try? Evaluator.evaluate(node, workingUnitMillimetres: unit.millimetres, resolve: { _ in nil }) {
            switch v.kind {
            case .length: return v.n
            case .scalar: return v.n * unit.millimetres
            case .boolean: return nil
            }
        }
        return nil
    }
}
