import Foundation

/// Blocks on the clipboard, so they can be pasted into another page.
///
/// A paste is always a fresh copy: the new blocks share nothing with the old ones,
/// so editing one page never changes another. As with templates, a measurement
/// sheet's shared name stays behind with the page that published it.
public struct BlockClip: Codable, Equatable, Sendable {

    public struct Entry: Codable, Equatable, Sendable {
        public var kindRaw: String
        public var text: String?
        public var richTextData: Data?
        public var sheetData: Data?
        public var urlString: String?
        public var caption: String?
        public var assetID: UUID?
        public var tableData: Data?
        public var cardData: Data?
        /// A sewing block points at its garment; a pasted copy shows the same one.
        public var sewingID: UUID?
        public var looksData: Data?
        public var timelineData: Data?
    }

    public var entries: [Entry]

    /// The clipboard type Toile reads back. Other apps get plain text instead.
    public static let pasteboardType = "com.tatul.toile.blocks"

    public init(blocks: [Block]) {
        entries = blocks.map {
            Entry(kindRaw: $0.kindRaw, text: $0.text, richTextData: $0.richTextData,
                  sheetData: $0.sheetData, urlString: $0.urlString, caption: $0.caption,
                  assetID: $0.assetID, tableData: $0.tableData, cardData: $0.cardData,
                  sewingID: $0.sewingID, looksData: $0.looksData, timelineData: $0.timelineData)
        }
    }

    /// New blocks, not yet in any handout, numbered from `order`.
    public func makeBlocks(startingAt order: Int = 0) -> [Block] {
        entries.enumerated().map { offset, entry in
            let block = Block(kind: BlockKind(rawValue: entry.kindRaw) ?? .text, order: order + offset)
            block.text = entry.text
            block.richTextData = entry.richTextData
            block.sheetData = entry.sheetData
            block.urlString = entry.urlString
            block.caption = entry.caption
            block.assetID = entry.assetID
            block.tableData = entry.tableData
            block.cardData = entry.cardData
            block.sewingID = entry.sewingID
            block.looksData = entry.looksData
            block.timelineData = entry.timelineData
            return block
        }
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }

    public static func decode(_ data: Data) -> BlockClip? {
        guard let clip = try? JSONDecoder().decode(BlockClip.self, from: data),
              !clip.entries.isEmpty else { return nil }
        return clip
    }

    /// The same blocks as words, for pasting into Notes, Mail or a message.
    public var plainText: String {
        makeBlocks().compactMap { block -> String? in
            switch block.kind {
            case .measurements:
                guard let sheet = block.sheet else { return nil }
                let solution = sheet.solve()
                var lines = [(block.caption?.isEmpty == false ? block.caption! : "Measurements")]
                for row in sheet.rows {
                    let value = solution.values[row.key] != nil ? sheet.displayText(for: row.key, in: solution) : "—"
                    lines.append("\(row.label): \(value)")
                }
                return lines.joined(separator: "\n")
            case .link:
                return [block.caption, block.urlString].compactMap { $0 }.joined(separator: "\n")
            case .divider:
                return "—"
            case .patternCard:
                return block.card?.plainText
            case .sewing:
                return "Sewing order"
            case .looks:
                return block.looks?.plainText
            case .timeline:
                return block.timeline?.plainText()
            case .table:
                return block.table.map { [block.caption, $0.plainText].compactMap { $0 }.joined(separator: "\n") }
            case .text:
                return RichText.plainText(block.richText)
            default:
                return block.text ?? block.caption
            }
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
    }
}
