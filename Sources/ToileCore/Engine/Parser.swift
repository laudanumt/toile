import Foundation

public indirect enum Expr: Equatable, Sendable {
    case number(Double)          // a plain number as written
    case length(Double)          // a number with a unit, in millimetres
    case reference(String)       // another row
    case binary(String, Expr, Expr)
    case negate(Expr)
    case call(String, [Expr])
}

/// Precedence-climbing parser. Comparisons bind loosest, then + -, then * /,
/// then unary minus, then ^ which is right-associative.
public struct Parser {
    private let tokens: [Token]
    private var i = 0

    private static let precedence: [String: Int] = [
        "<": 1, ">": 1, "<=": 1, ">=": 1, "==": 1, "!=": 1,
        "+": 2, "-": 2,
        "*": 3, "/": 3,
        "^": 5
    ]
    private static let rightAssociative: Set<String> = ["^"]
    private static let unaryPrecedence = 4

    public init(_ tokens: [Token]) { self.tokens = tokens }

    private var current: Token { tokens[i] }

    private mutating func advance() -> Token {
        let t = tokens[i]
        if i < tokens.count - 1 { i += 1 }
        return t
    }

    public mutating func parse() throws -> Expr {
        let node = try expression(minPrecedence: 0)
        guard current.kind == .end else { throw EngineError.unexpectedToken(current.text) }
        return node
    }

    private mutating func expression(minPrecedence: Int) throws -> Expr {
        var lhs = try atom()
        while current.kind == .op, let prec = Parser.precedence[current.text], prec >= minPrecedence {
            let op = advance().text
            let next = Parser.rightAssociative.contains(op) ? prec : prec + 1
            let rhs = try expression(minPrecedence: next)
            lhs = .binary(op, lhs, rhs)
        }
        return lhs
    }

    private mutating func atom() throws -> Expr {
        let t = advance()
        switch t.kind {
        case .number: return .number(t.value)
        case .length: return .length(t.value)
        case .op:
            if t.text == "-" { return .negate(try expression(minPrecedence: Parser.unaryPrecedence)) }
            if t.text == "+" { return try expression(minPrecedence: Parser.unaryPrecedence) }
            throw EngineError.unexpectedToken(t.text)
        case .lparen:
            let node = try expression(minPrecedence: 0)
            guard advance().kind == .rparen else { throw EngineError.missingClosingParen }
            return node
        case .identifier:
            guard current.kind == .lparen else { return .reference(t.text) }
            _ = advance()
            var args: [Expr] = []
            if current.kind != .rparen {
                args.append(try expression(minPrecedence: 0))
                while current.kind == .comma {
                    _ = advance()
                    args.append(try expression(minPrecedence: 0))
                }
            }
            guard advance().kind == .rparen else { throw EngineError.missingClosingParen }
            return .call(t.text.lowercased(), args)
        case .end:
            throw EngineError.unexpectedToken("")
        case .rparen, .comma:
            throw EngineError.unexpectedToken(t.text)
        }
    }

    /// Convenience: formula text straight to an expression tree.
    public static func parse(_ source: String) throws -> Expr {
        var p = Parser(try Tokenizer.tokenize(source))
        return try p.parse()
    }
}

public extension Expr {
    /// Every row this expression depends on.
    var references: Set<String> {
        switch self {
        case .reference(let name):      return [name]
        case .binary(_, let l, let r):  return l.references.union(r.references)
        case .negate(let e):            return e.references
        case .call(_, let args):        return args.reduce(into: Set<String>()) { $0.formUnion($1.references) }
        case .number, .length:          return []
        }
    }
}
