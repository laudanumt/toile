import Foundation

/// A small grid for a handout: a pattern card's pieces with how many to cut and how
/// much fabric each takes, a list of details, notes beside their labels.
///
/// Every cell is text, so "2 + 2 mirrored" or "¾ yd" can be written as you would on
/// paper. Columns marked as numbers add up in a Total row, reading the number at
/// the start of each cell ("1¼ yd" counts as 1.25).
public struct TableData: Codable, Equatable, Sendable {

    public struct Column: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID = UUID()
        public var title: String
        /// Adds up in the Total row.
        public var isNumeric: Bool
        public init(_ title: String, numeric: Bool = false) {
            self.title = title
            self.isNumeric = numeric
        }
    }

    public struct Row: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID = UUID()
        public var cells: [String]
        /// A band across the table naming the group of rows under it, like
        /// "CIRCUMFERENCE" on a sizing chart. Only the first cell is shown; the rest
        /// are kept so that turning the row back into an ordinary one loses nothing.
        public var isHeading: Bool = false

        /// A heading that actually names its group. One with no words is a plain
        /// break between groups, which a chart may rule without labelling.
        public var isNamedHeading: Bool {
            isHeading && !(cells.first ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        }

        public init(_ cells: [String], isHeading: Bool = false) {
            self.cells = cells
            self.isHeading = isHeading
        }

        /// Written by hand because a synthesised decoder insists on every key, and
        /// every table saved before headings existed has no `isHeading` in it.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
            cells = try c.decode([String].self, forKey: .cells)
            isHeading = try c.decodeIfPresent(Bool.self, forKey: .isHeading) ?? false
        }
    }

    public var columns: [Column]
    public var rows: [Row]
    public var showsTotal: Bool

    public init(columns: [Column], rows: [Row] = [], showsTotal: Bool = false) {
        self.columns = columns
        self.rows = rows
        self.showsTotal = showsTotal
        normalise()
    }

    /// A table with `count` empty rows.
    public init(columns: [Column], emptyRows count: Int, showsTotal: Bool = false) {
        self.init(columns: columns,
                  rows: (0..<count).map { _ in Row(Array(repeating: "", count: columns.count)) },
                  showsTotal: showsTotal)
    }

    /// Every row has exactly one cell per column.
    public mutating func normalise() {
        for i in rows.indices {
            if rows[i].cells.count < columns.count {
                rows[i].cells += Array(repeating: "", count: columns.count - rows[i].cells.count)
            } else if rows[i].cells.count > columns.count {
                rows[i].cells = Array(rows[i].cells.prefix(columns.count))
            }
        }
    }

    public mutating func addRow(after rowID: UUID? = nil) {
        let row = Row(Array(repeating: "", count: columns.count))
        if let rowID, let index = rows.firstIndex(where: { $0.id == rowID }) {
            rows.insert(row, at: index + 1)
        } else {
            rows.append(row)
        }
    }

    public mutating func removeRow(_ rowID: UUID) {
        rows.removeAll { $0.id == rowID }
    }

    public mutating func addColumn(_ title: String = "Column", numeric: Bool = false) {
        columns.append(Column(title, numeric: numeric))
        normalise()
    }

    public mutating func removeColumn(_ columnID: UUID) {
        guard columns.count > 1, let index = columns.firstIndex(where: { $0.id == columnID }) else { return }
        columns.remove(at: index)
        for i in rows.indices where index < rows[i].cells.count { rows[i].cells.remove(at: index) }
    }

    // MARK: - totals

    /// The sum of a numeric column, or nil for a text column or one with no numbers.
    public func total(ofColumn index: Int) -> Double? {
        guard columns.indices.contains(index), columns[index].isNumeric else { return nil }
        let numbers = rows.compactMap { row -> Double? in
            guard !row.isHeading, row.cells.indices.contains(index) else { return nil }
            return Self.leadingNumber(row.cells[index])
        }
        return numbers.isEmpty ? nil : numbers.reduce(0, +)
    }

    /// The total as you would write it: "6", "2.75", "2¾" — whichever is shorter
    /// to read, with the unit of the first cell that has one ("2¾ yd").
    public func totalText(ofColumn index: Int) -> String {
        guard let sum = total(ofColumn: index) else { return "" }
        let unit = rows.lazy.compactMap { row -> String? in
            guard !row.isHeading, row.cells.indices.contains(index) else { return nil }
            return Self.trailingUnit(row.cells[index])
        }.first
        return Self.format(sum) + (unit.map { " " + $0 } ?? "")
    }

    private static let fractionGlyphs: [Character: Double] = [
        "½": 0.5, "¼": 0.25, "¾": 0.75, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875,
        "⅓": 1.0 / 3, "⅔": 2.0 / 3
    ]

    /// The number a cell starts with: "2", "1.5", "1/2", "1 1/2", "1½ yd", "¾". Nil
    /// when the cell does not start with a number.
    public static func leadingNumber(_ cell: String) -> Double? {
        let s = cell.trimmingCharacters(in: .whitespaces)
        func match(_ pattern: String) -> [String?]? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
                  m.range.length > 0 else { return nil }
            return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } }
        }
        // A written fraction first, so "1/2" is a half and not a 1 with "/2" after it.
        if let g = match(#"^(?:(\d+)\s+)?(\d+)/(\d+)"#),
           let a = g[2].flatMap(Double.init), let b = g[3].flatMap(Double.init), b != 0 {
            return (g[1].flatMap(Double.init) ?? 0) + a / b
        }
        if let g = match(#"^(\d+(?:\.\d+)?)?\s*([½¼¾⅛⅜⅝⅞⅓⅔])?"#) {
            let whole = g[1].flatMap(Double.init)
            let glyph = g[2]?.first.flatMap { fractionGlyphs[$0] }
            if whole == nil && glyph == nil { return nil }
            return (whole ?? 0) + (glyph ?? 0)
        }
        return nil
    }

    /// Units a total can carry over. Only these, so "1 on fold" totals as a plain
    /// number rather than "5 fold".
    private static let units: Set<String> = ["yd", "yds", "yard", "yards", "m", "cm", "mm",
                                             "in", "inch", "inches", "\"", "″", "pcs", "pc"]

    /// The unit after the number: "yd" in "1½ yd". Nil when there is none.
    static func trailingUnit(_ cell: String) -> String? {
        let s = cell.trimmingCharacters(in: .whitespaces)
        guard leadingNumber(s) != nil,
              let range = s.range(of: #"[A-Za-z"″]+\.?$"#, options: .regularExpression) else { return nil }
        let unit = String(s[range]).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return units.contains(unit.lowercased()) ? unit : nil
    }

    static func format(_ v: Double) -> String {
        if abs(v - v.rounded()) < 0.0001 { return String(Int(v.rounded())) }
        let whole = Int(v.rounded(.down))
        let frac = v - Double(whole)
        let glyphs: [(Double, String)] = [(0.25, "¼"), (0.5, "½"), (0.75, "¾"), (0.125, "⅛"),
                                          (0.375, "⅜"), (0.625, "⅝"), (0.875, "⅞")]
        if let g = glyphs.first(where: { abs($0.0 - frac) < 0.0001 }) {
            return (whole == 0 ? "" : String(whole)) + g.1
        }
        return String(format: "%.2f", v)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
    }

    // MARK: - storage

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
    public static func decode(_ data: Data) -> TableData? { try? JSONDecoder().decode(TableData.self, from: data) }

    /// Words for search, export to other apps and the PDF.
    public var plainText: String {
        var lines = [columns.map(\.title).joined(separator: "\t")]
        lines += rows.map { $0.isHeading ? ($0.cells.first ?? "") : $0.cells.joined(separator: "\t") }
        if showsTotal {
            lines.append((["Total"] + columns.indices.dropFirst().map { totalText(ofColumn: $0) })
                .joined(separator: "\t"))
        }
        return lines.joined(separator: "\n")
    }
}
