import Foundation

public struct Evaluator {

    /// The rule that makes drafting formulas read naturally.
    ///
    /// A bare number is a plain number when multiplying or dividing — `bust/8` divides
    /// by eight — but a measurement in the sheet's working unit when adding or
    /// subtracting, so `bust/8 + 10.5` adds ten and a half centimetres rather than
    /// ten and a half millimetres or a meaningless pure number.
    private static func coerceForAddition(_ a: Value, _ b: Value, workingMM: Double) -> (Value, Value) {
        if a.kind == .length && b.kind == .scalar { return (a, .length(b.n * workingMM)) }
        if a.kind == .scalar && b.kind == .length { return (.length(a.n * workingMM), b) }
        return (a, b)
    }

    public static func evaluate(_ node: Expr,
                                workingUnitMillimetres workingMM: Double,
                                resolve: (String) -> Value?) throws -> Value {

        func ev(_ e: Expr) throws -> Value {
            try evaluate(e, workingUnitMillimetres: workingMM, resolve: resolve)
        }

        switch node {
        case .number(let v): return .scalar(v)
        case .length(let mm): return .length(mm)

        case .reference(let name):
            guard let v = resolve(name) else { throw EngineError.unknownReference(name) }
            return v

        case .negate(let inner):
            let v = try ev(inner)
            return Value(v.kind, -v.n)

        case .binary(let op, let lhs, let rhs):
            let rawA = try ev(lhs), rawB = try ev(rhs)

            switch op {
            case "+", "-":
                let (a, b) = coerceForAddition(rawA, rawB, workingMM: workingMM)
                guard a.kind == b.kind else {
                    throw EngineError.cannotCombine(op == "+" ? "add" : "subtract", a.kind, b.kind)
                }
                return Value(a.kind, op == "+" ? a.n + b.n : a.n - b.n)

            case "*":
                if rawA.kind == .length && rawB.kind == .length { throw EngineError.areaFromMultiplication }
                if rawA.kind == .length || rawB.kind == .length { return .length(rawA.n * rawB.n) }
                return .scalar(rawA.n * rawB.n)

            case "/":
                guard rawB.n != 0 else { throw EngineError.divisionByZero }
                if rawA.kind == .length && rawB.kind == .length { return .scalar(rawA.n / rawB.n) }
                if rawA.kind == .length { return .length(rawA.n / rawB.n) }
                if rawB.kind == .length { throw EngineError.numberDividedByMeasurement }
                return .scalar(rawA.n / rawB.n)

            case "^":
                guard rawA.kind != .length, rawB.kind != .length else { throw EngineError.powerNeedsPlainNumbers }
                return .scalar(pow(rawA.n, rawB.n))

            default:
                let (a, b) = coerceForAddition(rawA, rawB, workingMM: workingMM)
                guard a.kind == b.kind else { throw EngineError.cannotCombine("compare", a.kind, b.kind) }
                let epsilon = 1e-9
                switch op {
                case "<":  return .boolean(a.n < b.n)
                case ">":  return .boolean(a.n > b.n)
                case "<=": return .boolean(a.n <= b.n)
                case ">=": return .boolean(a.n >= b.n)
                case "==": return .boolean(abs(a.n - b.n) < epsilon)
                case "!=": return .boolean(abs(a.n - b.n) >= epsilon)
                default:   throw EngineError.unexpectedToken(op)
                }
            }

        case .call(let name, let args):
            // if() is evaluated lazily so an unused branch cannot fail.
            if name == "if" {
                guard args.count == 3 else { throw EngineError.wrongArgumentCount("if", expected: 3) }
                let condition = try ev(args[0])
                if condition.isTrue { return try ev(args[1]) }
                return try ev(args[2])
            }

            let values = try args.map(ev)

            switch name {
            case "round8", "round16", "round32":
                guard values.count == 1 else { throw EngineError.wrongArgumentCount(name, expected: 1) }
                guard values[0].kind == .length else { throw EngineError.needsMeasurement(name) }
                let denom: Double = name == "round8" ? 8 : (name == "round16" ? 16 : 32)
                let inches = values[0].n / millimetresPerInch
                return .length((inches * denom).rounded() / denom * millimetresPerInch)

            case "round":
                guard let first = values.first else { throw EngineError.wrongArgumentCount("round", expected: 1) }
                let places = values.count > 1 ? Int(values[1].n) : 0
                let factor = pow(10.0, Double(places))
                if first.kind == .length {
                    let inWorking = first.n / workingMM
                    return .length((inWorking * factor).rounded() / factor * workingMM)
                }
                return .scalar((first.n * factor).rounded() / factor)

            case "min", "max":
                guard !values.isEmpty else { throw EngineError.wrongArgumentCount(name, expected: 1) }
                var items = values
                let kinds = Set(items.map(\.kind))
                if kinds == [.length, .scalar] {
                    items = items.map { $0.kind == .length ? $0 : .length($0.n * workingMM) }
                } else if kinds.count > 1 {
                    throw EngineError.mixedArgumentKinds(name)
                }
                let numbers = items.map(\.n)
                let picked = name == "min" ? numbers.min()! : numbers.max()!
                return Value(items[0].kind, picked)

            case "abs":
                guard values.count == 1 else { throw EngineError.wrongArgumentCount("abs", expected: 1) }
                return Value(values[0].kind, abs(values[0].n))

            case "floor", "ceil":
                guard values.count == 1 else { throw EngineError.wrongArgumentCount(name, expected: 1) }
                let v = values[0]
                let round: (Double) -> Double = name == "floor" ? { $0.rounded(.down) } : { $0.rounded(.up) }
                if v.kind == .length { return .length(round(v.n / workingMM) * workingMM) }
                return .scalar(round(v.n))

            case "sqrt":
                guard values.count == 1 else { throw EngineError.wrongArgumentCount("sqrt", expected: 1) }
                guard values[0].kind != .length else { throw EngineError.needsPlainNumber("sqrt") }
                guard values[0].n >= 0 else { throw EngineError.negativeSquareRoot }
                return .scalar(sqrt(values[0].n))

            default:
                throw EngineError.unknownFunction(name)
            }
        }
    }

    /// The functions a formula may use, for the editor's help list.
    public static let functionHelp: [(name: String, signature: String, what: String)] = [
        ("if",      "if(test, then, otherwise)", "Picks one of two values."),
        ("round8",  "round8(value)",             "Snaps a measurement to the nearest 1/8 inch."),
        ("round16", "round16(value)",            "Snaps a measurement to the nearest 1/16 inch."),
        ("round32", "round32(value)",            "Snaps a measurement to the nearest 1/32 inch."),
        ("round",   "round(value, places)",      "Rounds to a number of decimal places."),
        ("min",     "min(a, b, …)",              "The smallest of the values."),
        ("max",     "max(a, b, …)",              "The largest of the values."),
        ("abs",     "abs(value)",                "Drops a minus sign."),
        ("floor",   "floor(value)",              "Rounds down."),
        ("ceil",    "ceil(value)",               "Rounds up."),
        ("sqrt",    "sqrt(number)",              "Square root of a plain number.")
    ]
}
