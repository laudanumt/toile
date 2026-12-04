import Foundation

/// Whole pages to start from, as opposed to a single block. A new handout made
/// from one gets all of its blocks, ready to fill in.
public struct PageTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let symbol: String
    public let summary: String

    /// The new page's title. A fitting carries its date, so a project's fittings
    /// read as a log: "Fitting · Dec 4, 2026".
    public func newTitle(on date: Date = Date()) -> String {
        if id == PageTemplates.collection.id { return "Collection" }
        guard id == PageTemplates.fitting.id else { return name }
        return "\(name) \u{00B7} \(date.formatted(date: .abbreviated, time: .omitted))"
    }

    /// Fresh blocks for a new handout, numbered from 0.
    public func makeBlocks() -> [Block] {
        var blocks: [Block] = []
        func add(_ kind: BlockKind, _ configure: (Block) -> Void = { _ in }) {
            let block = Block(kind: kind, order: blocks.count)
            configure(block)
            blocks.append(block)
        }
        switch id {
        case PageTemplates.patternCard.id:
            // One block, so the card stays one form, laid out like the printed one.
            add(.patternCard) { $0.card = PatternCard() }
        case PageTemplates.fitting.id:
            // One fitting, one page: what was tried on, what it looked like, what
            // was wrong, and what changes before the next one.
            add(.table) {
                $0.caption = "Fitting"
                $0.table = TableData(columns: [.init("Detail"), .init("")], rows: [
                    .init(["Date", Date().formatted(date: .abbreviated, time: .omitted)]),
                    .init(["Garment", ""]),
                    .init(["Worn by", ""]),
                    .init(["Version", "Toile 1"]),
                ])
            }
            add(.heading) { $0.text = "Photos" }
            add(.image)
            add(.image)
            add(.table) {
                $0.caption = "What to fix"
                $0.table = TableData(columns: [.init("Where"), .init("What is wrong"), .init("Change")],
                                     emptyRows: 5)
            }
            add(.heading) { $0.text = "Notes for next fitting" }
            add(.text)
        case PageTemplates.collection.id:
            // A collection on one page: the idea, the mood, the looks and how far
            // each one is, what it is made of, and when each stage is due.
            add(.text) { $0.richText = AttributedString("Season, concept, mood") }
            add(.heading) { $0.text = "Mood" }
            add(.image)
            add(.image)
            add(.looks) { $0.looks = LooksBoard(emptyLooks: 6) }
            add(.table) {
                $0.caption = "Fabrics"
                $0.table = TableData(columns: [.init("Fabric"), .init("Content"), .init("Supplier"),
                                               .init("Price", numeric: true)], emptyRows: 3)
            }
            add(.table) {
                $0.caption = "Timeline"
                $0.table = TableData(columns: [.init("Milestone"), .init("Date"), .init("Done")],
                                     rows: ["Research", "Sketches", "Patterns", "Toiles", "Samples", "Photoshoot"]
                                        .map { .init([$0, "", ""]) })
            }
        default:
            break
        }
        return blocks
    }
}

public enum PageTemplates {
    public static let patternCard = PageTemplate(
        id: "pattern-card", name: "Pattern card", symbol: "scissors",
        summary: "Style details, pieces with cut and yield, sketches, notes and swatches.")

    public static let fitting = PageTemplate(
        id: "fitting", name: "Fitting", symbol: "person.crop.rectangle",
        summary: "One fitting: the date, the garment and who wore it, photos, what to fix and what changes next.")

    public static let collection = PageTemplate(
        id: "collection", name: "Collection Plan", symbol: "square.grid.2x2",
        summary: "Concept and mood, a board of looks with each one's stage, fabrics and a timeline.")

    public static let all: [PageTemplate] = [fitting, collection, patternCard]
}
