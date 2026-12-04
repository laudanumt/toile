import Foundation
import SwiftData

/// A block saved for reuse: a sleeve-draft sheet, a standard heading and paragraph,
/// a link you keep pasting. Saving copies the block; using the template copies it
/// again. Neither side ever edits the other, so changing a handout cannot quietly
/// change a template, and the other way round.
@Model
public final class BlockTemplate {
    public var id: UUID = UUID()
    public var name: String = ""
    public var kindRaw: String = BlockKind.text.rawValue
    public var text: String?
    public var richTextData: Data?
    public var sheetData: Data?
    public var urlString: String?
    public var caption: String?
    public var assetID: UUID?
    public var tableData: Data?
    public var cardData: Data?
    /// An encoded LooksBoard, for a saved looks board.
    public var looksData: Data?
    /// An encoded CollectionTimeline, for a saved timeline.
    public var timelineData: Data?
    public var createdAt: Date = Date()
    /// In the Trash when set. Optional, so the store stays CloudKit-safe.
    public var deletedAt: Date?

    /// - Parameter clearingNumbers: for a measurement block, keep the rows and the
    ///   formulas but drop the numbers typed in, so the template starts empty the
    ///   way a printed form does. Ignored for every other kind of block.
    public init(name: String, from block: Block, clearingNumbers: Bool = false) {
        self.id = UUID()
        self.name = name
        self.kindRaw = block.kindRaw
        self.text = block.text
        self.richTextData = block.richTextData
        self.urlString = block.urlString
        self.caption = block.caption
        self.assetID = block.assetID
        self.tableData = block.tableData
        self.cardData = block.cardData
        self.looksData = block.looksData
        self.timelineData = block.timelineData
        self.createdAt = Date()
        if var sheet = block.sheet {
            if clearingNumbers {
                for index in sheet.rows.indices { sheet.rows[index].inputValue = nil }
            }
            self.sheetData = try? JSONEncoder().encode(sheet)
        }
        // A sheet's shared name belongs to the handout it is published from, so a
        // template never carries it: two copies would publish the same name.
    }

    public var kind: BlockKind {
        get { BlockKind(rawValue: kindRaw) ?? .text }
        set { kindRaw = newValue.rawValue }
    }

    public var sheet: MeasurementSheet? {
        guard let data = sheetData else { return nil }
        return try? JSONDecoder().decode(MeasurementSheet.self, from: data)
    }

    /// A new block made from this template, ready to be put into a handout.
    public func makeBlock(order: Int) -> Block {
        let block = Block(kind: kind, order: order)
        block.text = text
        block.richTextData = richTextData
        block.sheetData = sheetData
        block.urlString = urlString
        block.caption = caption
        block.assetID = assetID
        block.tableData = tableData
        block.cardData = cardData
        block.looksData = looksData
        block.timelineData = timelineData
        return block
    }

    /// What to call it if you do not say: the heading or the first words of the
    /// text, otherwise the kind of block.
    public static func suggestedName(for block: Block) -> String {
        let words = (block.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty {
            let firstLine = words.split(separator: "\n").first.map(String.init) ?? words
            return firstLine.count > 40 ? String(firstLine.prefix(40)) + "\u{2026}" : firstLine
        }
        if block.kind == .measurements {
            let name = (block.caption ?? "").trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? "Measurements" : name
        }
        return block.kind.label
    }

    /// Whether this kind can hold numbers worth clearing.
    public static func hasNumbers(_ block: Block) -> Bool {
        block.sheet?.rows.contains { $0.inputValue != nil } ?? false
    }
}

extension BlockTemplate: Trashable {}
