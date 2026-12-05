import Foundation

/// One line of a measurement block: either a number you type in, or a formula.
public struct SheetRow: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// The name formulas use. Lower-case, no spaces; derived from the label.
    public var key: String
    /// What the row is called on screen. May contain spaces; referenced as [Back width].
    public var label: String
    /// A formula, or nil for a row you type into.
    public var formula: String?
    /// Millimetres for a measurement row; the plain number for a number row.
    public var inputValue: Double?
    /// What this row is. Declaring it is what lets `if(bust > 90, 7, 5.5)` mean 7 cm.
    public var kind: ValueKind
    public var note: String?
    /// Which standard measurement this row is, when it is one. Rows that share a
    /// standard are the same measurement, however the form spelled it — which is how
    /// a draft picks up a client's numbers without being pointed at them.
    public var standardID: String?

    public init(id: UUID = UUID(), key: String, label: String, formula: String? = nil,
                inputValue: Double? = nil, kind: ValueKind = .length, note: String? = nil,
                standardID: String? = nil) {
        self.id = id; self.key = key; self.label = label; self.formula = formula
        self.inputValue = inputValue; self.kind = kind; self.note = note
        // Worked out from the label unless stated, so a template written without
        // thinking about standards still lines up with every other sheet.
        self.standardID = standardID
            ?? StandardMeasurements.find(label)?.id
            ?? StandardMeasurements.find(key)?.id
    }

    public var standard: StandardMeasurement? {
        standardID.flatMap { id in StandardMeasurements.all.first { $0.id == id } }
    }

    public var isInput: Bool { formula == nil }

    /// Turns "Back width" into "back_width" for use as a formula name.
    public static func makeKey(from label: String, existing: Set<String> = []) -> String {
        let lowered = label.lowercased()
        var out = ""
        for ch in lowered {
            if ch.isLetter || ch.isNumber { out.append(ch) }
            else if !out.hasSuffix("_") { out.append("_") }
        }
        while out.hasSuffix("_") { out.removeLast() }
        while out.hasPrefix("_") { out.removeFirst() }
        if out.isEmpty { out = "row" }
        if let first = out.first, first.isNumber { out = "r" + out }
        var candidate = out
        var n = 2
        while existing.contains(candidate) { candidate = "\(out)_\(n)"; n += 1 }
        return candidate
    }
}

public struct SheetSolution: Sendable {
    public var values: [String: Value] = [:]
    public var errors: [String: EngineError] = [:]
    /// Rows whose value came from another sheet in the project rather than being
    /// typed here, with the name of the sheet it came from.
    public var inherited: [String: String] = [:]
    /// The order rows were resolved in, dependencies first.
    public var order: [String] = []

    public func value(_ key: String) -> Value? { values[key] }
    public func error(_ key: String) -> EngineError? { errors[key] }
}

/// A measurement block. Rows may be declared in any order; the sheet works out the
/// dependency order itself, so a formula may reference a row defined further down.
public struct MeasurementSheet: Codable, Equatable, Sendable {
    public var rows: [SheetRow]
    /// The unit a bare number in a formula is read in.
    public var workingUnit: LengthUnit
    /// The unit values are shown in. Changing this never alters a stored number.
    public var displayUnit: LengthUnit
    public var precision: FractionPrecision

    public init(rows: [SheetRow] = [],
                workingUnit: LengthUnit = .inch,
                displayUnit: LengthUnit = .inch,
                precision: FractionPrecision = .eighth) {
        self.rows = rows
        self.workingUnit = workingUnit
        self.displayUnit = displayUnit
        self.precision = precision
    }

    private var byKey: [String: SheetRow] {
        Dictionary(rows.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Resolves a name written in a formula to a row key, accepting the key itself,
    /// a different capitalisation, or the row's on-screen label.
    public func resolveName(_ name: String) -> String? {
        let table = byKey
        if table[name] != nil { return name }
        let needle = name.trimmingCharacters(in: .whitespaces).lowercased()
        for row in rows where row.key.lowercased() == needle { return row.key }
        for row in rows where row.label.trimmingCharacters(in: .whitespaces).lowercased() == needle { return row.key }
        return nil
    }

    /// Every name a formula here may write: the rows as they are labelled, their
    /// keys, and whatever the project publishes.
    func knownNames(external: [String: Value]) -> [String] {
        rows.map(\.label) + rows.map(\.key) + external.keys.filter { !$0.contains(":") }
    }

    /// What a row's formula should be handed to the parser as. Words become symbols;
    /// a formula already written in symbols is left exactly as it was.
    func parseSource(for formula: String, external: [String: Value]) -> FormulaLanguage.Normalised {
        FormulaLanguage.normalise(formula,
                                  names: knownNames(external: external),
                                  resolves: { [self] name in
                                      resolveName(name) != nil
                                          || Self.externalValue(for: name, in: external) != nil
                                  })
    }

    /// Solves every row it can. A broken row does not stop the others: it gets its own
    /// error and anything downstream of it is marked as waiting, so the sheet stays usable
    /// while you are still typing.
    /// Solves the sheet.
    ///
    /// - Parameter external: values published by other sheets in the same project,
    ///   keyed by lower-cased row label and by "sheet name: row label". A name that is
    ///   not a row here is looked for among these, so one handout's draft can be built
    ///   from the model measurements recorded in another.
    /// - Parameter sources: which published sheet each standard measurement came from,
    ///   so a row can say where its number is coming from.
    public func solve(external: [String: Value] = [:],
                      sources: [String: String] = [:]) -> SheetSolution {
        var solution = SheetSolution()
        let table = byKey

        // 1. Parse each formula, recording per-row failures.
        var parsed: [String: Expr] = [:]
        var dependencies: [String: Set<String>] = [:]
        for row in rows {
            guard let formula = row.formula, !formula.trimmingCharacters(in: .whitespaces).isEmpty else {
                dependencies[row.key] = []
                continue
            }
            do {
                var source = formula
                switch parseSource(for: formula, external: external) {
                case .unchanged, .unreadable:
                    break
                case .rewritten(let rewritten):
                    source = rewritten
                case .unknownName(let name, let nearest):
                    // A word where a measurement should be: say so plainly, rather
                    // than leaving the parser to complain about the second word of it.
                    throw EngineError.noRowCalled(name, nearest: nearest)
                }
                let expr = try Parser.parse(source)
                parsed[row.key] = expr
                var deps: Set<String> = []
                for name in expr.references {
                    if let key = resolveName(name) {
                        deps.insert(key)
                    } else if externalValue(for: name, in: external) == nil {
                        throw EngineError.rowReferencesUnknown(row: row.label, name: name)
                    }
                    // A name answered by another sheet creates no local dependency.
                }
                dependencies[row.key] = deps
            } catch let e as EngineError {
                solution.errors[row.key] = e
                dependencies[row.key] = []
            } catch {
                solution.errors[row.key] = .unexpectedToken(formula)
                dependencies[row.key] = []
            }
        }

        // 2. Depth-first topological order, marking any cycle it walks into.
        var state: [String: Int] = [:]   // 0 unvisited, 1 in progress, 2 done
        var order: [String] = []

        func visit(_ key: String, _ stack: [String]) {
            switch state[key] ?? 0 {
            case 2: return
            case 1:
                let start = stack.firstIndex(of: key) ?? 0
                let cycle = Array(stack[start...]) + [key]
                let labels = cycle.map { table[$0]?.label ?? $0 }
                for member in cycle where solution.errors[member] == nil {
                    solution.errors[member] = .circularFormula(labels)
                }
                return
            default: break
            }
            state[key] = 1
            for dep in (dependencies[key] ?? []).sorted() {
                visit(dep, stack + [key])
            }
            state[key] = 2
            order.append(key)
        }
        for row in rows { visit(row.key, []) }
        solution.order = order

        // 3. Evaluate in order, propagating rather than hiding upstream problems.
        for key in order {
            guard let row = table[key] else { continue }
            if solution.errors[key] != nil { continue }

            if let expr = parsed[key] {
                if let blocked = (dependencies[key] ?? []).first(where: { solution.errors[$0] != nil }) {
                    let label = table[blocked]?.label ?? blocked
                    // Missing a measurement is an ordinary state, not a mistake;
                    // a broken formula is a mistake. They should not read alike.
                    switch solution.errors[blocked] {
                    case .awaitingInput, .awaitingValue:
                        solution.errors[key] = .awaitingValue(label)
                    default:
                        solution.errors[key] = .dependsOnBrokenRow(label)
                    }
                    continue
                }
                do {
                    var result = try Evaluator.evaluate(
                        expr,
                        workingUnitMillimetres: workingUnit.millimetres,
                        resolve: { [self] name in
                            if let k = resolveName(name), let value = solution.values[k] { return value }
                            return Self.externalValue(for: name, in: external)
                        })
                    // The row declares what it is.
                    if row.kind == .length && result.kind == .scalar {
                        result = .length(result.n * workingUnit.millimetres)
                    } else if row.kind == .scalar && result.kind == .length {
                        throw EngineError.rowIsPlainNumberButFormulaGivesMeasurement(row.label)
                    }
                    solution.values[key] = result
                } catch let e as EngineError {
                    solution.errors[key] = e
                } catch {
                    solution.errors[key] = .unexpectedToken(row.formula ?? "")
                }
            } else if let entered = row.inputValue {
                solution.values[key] = Value(row.kind, entered)
            } else if let standardID = row.standardID,
                      let shared = external["standard:" + standardID] {
                // Nothing typed here, but the project already knows this measurement.
                solution.values[key] = shared
                solution.inherited[key] = sources[standardID] ?? "this project"
            } else {
                solution.errors[key] = .awaitingInput(row.label)
            }
        }

        return solution
    }

    /// Looks a name up among published values: by its own wording first, then by the
    /// standard measurement it names.
    static func externalValue(for name: String, in external: [String: Value]) -> Value? {
        let needle = name.trimmingCharacters(in: .whitespaces).lowercased()
        if let direct = external[needle] { return direct }
        if let standard = StandardMeasurements.find(needle) {
            return external["standard:" + standard.id]
        }
        return nil
    }

    func externalValue(for name: String, in external: [String: Value]) -> Value? {
        Self.externalValue(for: name, in: external)
    }

    /// The text shown in a row's value cell.
    public func displayText(for key: String, in solution: SheetSolution) -> String {
        if let v = solution.values[key] {
            return ToileFormatter.display(v, unit: displayUnit, precision: precision)
        }
        return "\u{2014}"
    }

    /// Whether a row is merely unmeasured rather than wrong, so the editor can show it
    /// quietly instead of shouting.
    public func isAwaiting(_ key: String, in solution: SheetSolution) -> Bool {
        switch solution.errors[key] {
        case .awaitingInput, .awaitingValue: return true
        default: return false
        }
    }
}


public extension MeasurementSheet {

    /// A sheet published to its project, so other handouts can build on it.
    struct Shared: Sendable {
        public let name: String
        public let sheet: MeasurementSheet
        public init(name: String, sheet: MeasurementSheet) {
            self.name = name
            self.sheet = sheet
        }
    }

    /// Flattens published sheets into the lookup table `solve(external:)` expects.
    ///
    /// Each row is offered under its own label and under "sheet name: row label".
    /// Where two sheets use the same row label, the qualified form is the way to say
    /// which you meant; the bare label goes to whichever came first, so the qualified
    /// form is what the editor inserts.
    static func externalValues(from shared: [Shared]) -> [String: Value] {
        var out: [String: Value] = [:]
        for item in shared {
            let solution = item.sheet.solve()
            for row in item.sheet.rows {
                guard let value = solution.values[row.key] else { continue }
                let label = row.label.lowercased()
                let qualified = "\(item.name.lowercased()): \(label)"
                out[qualified] = value
                if out[label] == nil { out[label] = value }
                // Published under its standard identity too, which is what lets a
                // differently-worded row on another sheet find it.
                if let standardID = row.standardID, out["standard:" + standardID] == nil {
                    out["standard:" + standardID] = value
                }
            }
        }
        return out
    }

    /// Which published sheet each standard measurement came from.
    static func externalSources(from shared: [Shared]) -> [String: String] {
        var out: [String: String] = [:]
        for item in shared {
            let solution = item.sheet.solve()
            for row in item.sheet.rows {
                guard solution.values[row.key] != nil,
                      let standardID = row.standardID,
                      out[standardID] == nil else { continue }
                out[standardID] = item.name
            }
        }
        return out
    }

    /// The names another sheet could reference, for an insert menu.
    static func referenceNames(from shared: [Shared]) -> [(display: String, insert: String)] {
        shared.flatMap { item in
            item.sheet.rows.map { row in
                (display: "\(item.name) → \(row.label)",
                 insert: "[\(item.name): \(row.label)]")
            }
        }
    }
}
