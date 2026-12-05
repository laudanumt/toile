import Foundation

/// What a handout turns out to be, read from what is on the page.
///
/// A handout is not declared a fitting or a pattern card when it is made: it is
/// whatever its blocks add up to, and it can change as blocks come and go. So the
/// kind is worked out here, once, and the list, the gallery and the PDF all ask
/// this rather than each guessing for itself.
public enum HandoutKind: String, CaseIterable, Sendable {
    case patternCard, fitting, collection, sewing, measurements, table, document

    /// The drawn icon in Assets.xcassets.
    public var iconAsset: String { "icon.handout.\(rawValue.lowercased())" }

    /// The fallback for anywhere a drawn icon will not do, such as a menu.
    public var symbol: String {
        switch self {
        case .patternCard:  return "doc.plaintext"
        case .fitting:      return "person.crop.rectangle"
        case .collection:   return "square.grid.2x2"
        case .sewing:       return "checklist"
        case .measurements: return "ruler"
        case .table:        return "tablecells"
        case .document:     return "doc.text"
        }
    }

    public var title: String {
        switch self {
        case .patternCard:  return "Pattern card"
        case .fitting:      return "Fitting"
        case .collection:   return "Collection"
        case .sewing:       return "Sewing order"
        case .measurements: return "Measurements"
        case .table:        return "Table"
        case .document:     return "Document"
        }
    }

    /// What the page adds up to.
    ///
    /// The strongest signal wins, in the order below, because pages mix: a
    /// collection plan carries a table and a fitting carries images, so counting
    /// blocks or taking the first one would miscall both. A fitting has no block
    /// of its own, so it is known by the title its template gives it, which is
    /// why the title is read before the plainer blocks.
    public static func of(blocks: [BlockKind], title: String = "") -> HandoutKind {
        let kinds = Set(blocks)
        if kinds.contains(.patternCard) { return .patternCard }
        if kinds.contains(.looks) || kinds.contains(.timeline) { return .collection }
        if kinds.contains(.sewing) { return .sewing }

        let name = title.lowercased()
        if name.hasPrefix("fitting") { return .fitting }
        if name.hasPrefix("collection") { return .collection }

        if kinds.contains(.measurements) { return .measurements }
        if kinds.contains(.table) { return .table }
        return .document
    }
}

public extension Handout {
    /// What this handout is, from its blocks and its title.
    var kind: HandoutKind {
        HandoutKind.of(blocks: orderedBlocks.map(\.kind), title: title)
    }
}
