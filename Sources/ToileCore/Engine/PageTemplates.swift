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
            // Set the final deadline and every step gets its date and a countdown.
            add(.timeline) { $0.timeline = .standard() }
        case PageTemplates.maleChart.id:
            // A reference, not a worksheet: the figures are as printed on the
            // card, including the two that do not follow their own grading.
            add(.text) {
                $0.text = "Mature male, regular 5\'8\". Ease not included. Graded 2\" between sizes."
            }
            add(.table) {
                $0.caption = "Mature male measurement chart \u{2014} regular 5\'8\""
                $0.table = TableData(columns: [
                    .init("Measurement"), .init("36"), .init("38"),
                    .init("40"), .init("42"), .init("44")
                ], rows: [
                    .init(["CIRCUMFERENCE", "", "", "", "", ""], isHeading: true),
                    .init(["Chest", "38", "40", "42", "44", "46"]),
                    .init(["Waist", "32", "34", "36", "38", "40"]),
                    .init(["Hip", "39", "41", "43", "45", "47"]),
                    // The card rules a line here and names nothing after it: the
                    // girths end, and the flat measurements run to Back neck.
                    .init(["", "", "", "", "", ""], isHeading: true),
                    .init(["Full length — back", "17 3/8", "18 3/4", "18 1/8", "18 1/2", "18 7/8"]),
                    .init(["Full length — front", "16 1/4", "16 5/8", "17", "17 3/8", "17 3/4"]),
                    .init(["Center length — back", "16 1/2", "16 3/4", "17", "17 1/4", "17 1/2"]),
                    .init(["Center length — front", "13 7/8", "14 1/8", "14 3/8", "14 5/8", "14 7/8"]),
                    .init(["Across shoulder — back", "8 5/8", "8 7/8", "9 1/8", "9 3/8", "9 5/8"]),
                    .init(["Across shoulder — front", "8 1/4", "8 1/2", "8 3/4", "9", "9 1/4"]),
                    .init(["Shoulder slope — back", "16 3/16", "16 5/8", "17 1/16", "17 1/2", "17 15/16"]),
                    .init(["Shoulder slope — front", "16 15/16", "17 3/8", "17 13/16", "18 1/4", "18 11/16"]),
                    .init(["Across back", "8", "8 1/4", "8 1/2", "8 3/4", "9"]),
                    .init(["Across chest, front", "7 1/2", "7 3/4", "8", "8 1/4", "8 1/2"]),
                    .init(["Shoulder length", "6", "6 1/8", "6 1/4", "6 3/8", "6 1/2"]),
                    .init(["Waist arc — back", "8", "8 1/4", "8 1/2", "8 3/4", "9"]),
                    .init(["Waist arc — front", "8 1/4", "8 3/4", "9", "9 1/4", "9 1/2"]),
                    .init(["Seat depth", "7 1/2", "7 3/4", "8", "8 1/4", "8 1/2"]),
                    .init(["Back neck", "2 7/8", "3", "3 1/8", "3 1/4", "3 3/8"]),
                    .init(["LEG", "", "", "", "", ""], isHeading: true),
                    .init(["Thigh", "22", "23 1/4", "24 1/2", "25 3/4", "27"]),
                    .init(["Knee", "15", "15 1/2", "16", "16 1/2", "17"]),
                    .init(["Calf", "14", "14 1/2", "15", "15 1/2", "16"]),
                    .init(["LENGTH", "", "", "", "", ""], isHeading: true),
                    .init(["Ankle", "9", "9 1/2", "10", "10 1/2", "11"]),
                    .init(["Waist to ankle", "37 1/2", "37 3/4", "38", "38 1/4", "38 1/2"]),
                    .init(["Waist to knee", "23", "23 1/4", "23 1/2", "23 3/4", "24"]),
                    .init(["Waist to floor", "39 1/2", "39 3/4", "41", "41 1/4", "41 1/2"]),
                    .init(["Trunk (total)", "61 1/2", "63 1/2", "65 1/2", "66 7/8", "68 1/4"]),
                    .init(["Crotch length", "25 3/4", "27", "28", "29", "30"]),
                    .init(["Crotch depth (rise)", "9 3/4", "10 1/8", "10 1/2", "10 3/4", "11"]),
                ])
            }
            add(.heading) { $0.text = "Notes" }
            add(.text) {
                $0.text = """
                The card groups its rows with ruled lines: the three girths, then a
                block it rules off but does not name, then Leg and Length. Those
                breaks are kept here as they are drawn.

                Grading is how much a measurement grows between sizes. This card grades \
                2" on chest, waist and hip, and every other row holds a steady step of its \
                own. Five rows here do not, so they are copied exactly as printed rather \
                than tidied up.

                One looks like a misprint. Full length \u{2014} back reads 17 3/8, 18 3/4, 18 1/8, \
                18 1/2, 18 7/8: it rises 1 3/8 to size 38, then falls 5/8 to size 40, so the \
                back gets shorter as the size gets bigger. Every other step in the row is \
                3/8, which would put 17 3/4 at size 38.

                Four more grow steadily but change step partway, which may well be \
                deliberate: waist arc \u{2014} front steps 1/2 then 1/4; waist to floor jumps \
                1 1/4 at size 40; trunk (total) and crotch depth (rise) each change step \
                halfway along. Worth checking against the original before drafting.
                """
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

    public static let maleChart = PageTemplate(
        id: "male-measurement-chart", name: "Measurement chart \u{2014} mature male",
        symbol: "tablecells",
        summary: "Standard sizes 36 to 44, regular 5\'8\": circumference, leg and length measurements.")

    public static let all: [PageTemplate] = [fitting, collection, patternCard, maleChart]
}
