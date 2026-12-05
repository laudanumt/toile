import Foundation

public let millimetresPerInch: Double = 25.4

/// A unit a measurement can be shown in. Values are never stored in these —
/// storage is always millimetres, so switching units can never alter a number.
public enum LengthUnit: String, Codable, CaseIterable, Sendable {
    case mm, cm, m, inch

    public var millimetres: Double {
        switch self {
        case .mm:   return 1
        case .cm:   return 10
        case .m:    return 1000
        case .inch: return millimetresPerInch
        }
    }

    public var isImperial: Bool { self == .inch }

    public var shortName: String {
        switch self {
        case .mm: return "mm"
        case .cm: return "cm"
        case .m:  return "m"
        case .inch: return "in"
        }
    }
}

/// What a value is. Keeping measurements and plain numbers apart is what lets the
/// engine refuse nonsense such as multiplying two lengths together.
public enum ValueKind: String, Codable, Sendable {
    case length    // stored in millimetres
    case scalar    // a plain number: a ratio, a count, an ease factor
    case boolean   // the result of a comparison
}

public struct Value: Equatable, Sendable {
    public let kind: ValueKind
    /// Millimetres for `.length`; the plain number for `.scalar`; 0 or 1 for `.boolean`.
    public let n: Double

    public init(_ kind: ValueKind, _ n: Double) {
        self.kind = kind
        self.n = n
    }

    public static func length(_ mm: Double) -> Value { Value(.length, mm) }
    public static func scalar(_ v: Double) -> Value { Value(.scalar, v) }
    public static func boolean(_ b: Bool) -> Value { Value(.boolean, b ? 1 : 0) }

    public var isTrue: Bool { n != 0 }
}

public enum EngineError: Error, LocalizedError, Equatable {
    case unexpectedCharacter(Character)
    case unexpectedToken(String)
    case missingClosingParen
    case unclosedReference
    case zeroDenominator
    case divisionByZero
    case unknownReference(String)
    case noRowCalled(String, nearest: String?)
    case unknownFunction(String)
    case wrongArgumentCount(String, expected: Int)
    case areaFromMultiplication
    case numberDividedByMeasurement
    case powerNeedsPlainNumbers
    case cannotCombine(String, ValueKind, ValueKind)
    case needsMeasurement(String)
    case needsPlainNumber(String)
    case mixedArgumentKinds(String)
    case negativeSquareRoot
    case circularFormula([String])
    case rowReferencesUnknown(row: String, name: String)
    case rowIsPlainNumberButFormulaGivesMeasurement(String)
    case dependsOnBrokenRow(String)
    case awaitingInput(String)
    case awaitingValue(String)

    public var errorDescription: String? {
        switch self {
        case .unexpectedCharacter(let c):   return "Unexpected character “\(c)”."
        case .unexpectedToken(let t):       return t.isEmpty ? "The formula ends too early." : "Unexpected “\(t)”."
        case .missingClosingParen:          return "A closing bracket is missing."
        case .unclosedReference:            return "A reference in square brackets is not closed."
        case .zeroDenominator:              return "A fraction cannot have zero on the bottom."
        case .divisionByZero:               return "Division by zero."
        case .unknownReference(let n):      return "There is no row called “\(n)”."
        case .noRowCalled(let n, let nearest):
            guard let nearest else { return "No row called “\(n)”." }
            return "No row called “\(n)”. Did you mean “\(nearest)”?"
        case .unknownFunction(let n):       return "There is no function called “\(n)”."
        case .wrongArgumentCount(let n, let e): return "\(n)() takes \(e) argument\(e == 1 ? "" : "s")."
        case .areaFromMultiplication:       return "Multiplying two measurements gives an area, not a measurement."
        case .numberDividedByMeasurement:   return "A plain number cannot be divided by a measurement."
        case .powerNeedsPlainNumbers:       return "Powers need plain numbers, not measurements."
        case .cannotCombine(let op, let a, let b): return "Cannot \(op) a \(a.rawValue) and a \(b.rawValue)."
        case .needsMeasurement(let n):      return "\(n)() needs a measurement."
        case .needsPlainNumber(let n):      return "\(n)() needs a plain number."
        case .mixedArgumentKinds(let n):    return "\(n)() needs values of the same kind."
        case .negativeSquareRoot:           return "Square root of a negative number."
        case .circularFormula(let names):   return "Circular formula: " + names.joined(separator: " → ")
        case .rowReferencesUnknown(let row, let name): return "Row “\(row)” refers to “\(name)”, which does not exist."
        case .rowIsPlainNumberButFormulaGivesMeasurement(let row):
            return "Row “\(row)” is a plain number, but its formula gives a measurement."
        case .dependsOnBrokenRow(let row):
            return "Waiting on “\(row)”, which has a problem of its own."
        case .awaitingInput(let row):
            return "“\(row)” has not been measured yet."
        case .awaitingValue(let row):
            return "Waiting on “\(row)”."
        }
    }
}
