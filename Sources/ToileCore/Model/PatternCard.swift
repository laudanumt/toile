import Foundation

/// A pattern card, the one-page record a patternmaker keeps for a style: the style's
/// details around a flat sketch, the pieces with how many to cut and how much fabric
/// each takes, sketches, notes and swatches. Stored on one block so it stays one
/// form, laid out like the printed card.
public struct PatternCard: Codable, Equatable, Sendable {

    public struct Field: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID = UUID()
        public var label: String
        public var value: String
        public init(_ label: String, _ value: String = "") {
            self.label = label
            self.value = value
        }
    }

    /// Left of the flat sketch.
    public var leftFields: [Field]
    /// Right of the flat sketch.
    public var rightFields: [Field]
    public var flatSketch: UUID?
    public var pieces: TableData
    public var notes: [Field]
    public var sketches: [UUID]
    public var swatches: [UUID]
    /// Where you put each picture in its box, and how big. Optional so cards saved
    /// before pictures could be moved still open; a picture with no placement is
    /// laid out in a grid until you move it.
    public var placements: [String: Placement]?

    /// A picture's spot in its box, as fractions of the box: `x` and `y` are its
    /// top-left corner, `width` its width. Its height follows from the picture's own
    /// shape, so it is never stretched.
    public struct Placement: Codable, Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var width: Double
        public init(x: Double, y: Double, width: Double) {
            self.x = x
            self.y = y
            self.width = width
        }
    }

    /// Where a picture sits: where you put it, or fitted into its place in the
    /// starting grid. `aspect` is the picture's width over its height, and
    /// `boxAspect` the box's, so a fitted picture shows whole, never cut off.
    public func placement(for id: UUID, in list: [UUID], aspect: Double, boxAspect: Double) -> Placement {
        if let saved = placements?[id.uuidString] { return saved }
        let index = list.firstIndex(of: id) ?? 0
        return Self.fitted(aspect: aspect, boxAspect: boxAspect, in: Self.gridCell(index: index, count: list.count))
    }

    /// One cell of the starting grid, as fractions of the box: one picture gets the
    /// whole box, more share it.
    public static func gridCell(index: Int, count: Int) -> (x: Double, y: Double, width: Double, height: Double) {
        let columns = count <= 1 ? 1 : (count <= 4 ? 2 : 3)
        let rows = Int((Double(max(count, 1)) / Double(columns)).rounded(.up))
        let w = 1.0 / Double(columns), h = 1.0 / Double(rows)
        return (Double(index % columns) * w, Double(index / columns) * h, w, h)
    }

    /// As large as fits in the cell, with a small margin, centred.
    public static func fitted(aspect: Double, boxAspect: Double,
                              in cell: (x: Double, y: Double, width: Double, height: Double)) -> Placement {
        let inset = 0.04
        let cellW = cell.width * (1 - 2 * inset), cellH = cell.height * (1 - 2 * inset)
        let safeAspect = max(aspect, 0.01), safeBox = max(boxAspect, 0.01)
        // A picture `w` wide (as a fraction of the box) is w * boxAspect / aspect tall.
        var width = cellW
        var height = width * safeBox / safeAspect
        if height > cellH {
            height = cellH
            width = height * safeAspect / safeBox
        }
        return Placement(x: cell.x + (cell.width - width) / 2,
                         y: cell.y + (cell.height - height) / 2,
                         width: width)
    }

    public mutating func place(_ id: UUID, at placement: Placement) {
        var all = placements ?? [:]
        all[id.uuidString] = placement
        placements = all
    }

    /// The printed card has 21 lines for pieces.
    public static let pieceLines = 21

    public init() {
        leftFields = [Field("Style number"), Field("Style name"), Field("Description")]
        rightFields = [Field("Size range"), Field("Season"), Field("Patternmaker")]
        flatSketch = nil
        pieces = TableData(columns: [.init("Piece"), .init("Cut", numeric: true), .init("Yield", numeric: true)],
                           emptyRows: PatternCard.pieceLines, showsTotal: true)
        notes = [Field("Trims"), Field("Seam allowance"), Field("Directions"), Field("Other")]
        sketches = []
        swatches = []
    }

    /// Every picture on the card, for copying and for finding what a card uses.
    public var assetIDs: [UUID] { [flatSketch].compactMap { $0 } + sketches + swatches }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
    public static func decode(_ data: Data) -> PatternCard? { try? JSONDecoder().decode(PatternCard.self, from: data) }

    /// Words for search, for pasting into other apps.
    public var plainText: String {
        var lines = (leftFields + rightFields).map { "\($0.label): \($0.value)" }
        lines.append("")
        lines.append(pieces.plainText)
        lines.append("")
        lines += notes.map { "\($0.label): \($0.value)" }
        return lines.joined(separator: "\n")
    }
}
