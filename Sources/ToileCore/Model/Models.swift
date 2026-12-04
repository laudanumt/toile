import Foundation
import SwiftData

// SwiftData + CloudKit requires every stored property to be optional or to carry a
// default, and forbids unique constraints. Everything below obeys that, so the same
// schema syncs on iPhone, iPad and Mac without a second model.

public enum HandoutOrigin: String, Codable, CaseIterable, Sendable {
    case created    // written inside the app
    case imported   // built from a file you brought in
}

public enum BlockKind: String, Codable, CaseIterable, Sendable {
    case heading
    case text
    case image
    case video
    case measurements   // a live measurement sheet
    case attachment     // a PDF or other file shown as a card
    case link           // a web link, shown as a card you can open
    case divider
    case table          // a small grid: pieces, cut, yield
    case patternCard    // a whole pattern card, laid out like the printed form
    case sewing         // a garment's sewing order, ticked off step by step
    case looks          // a collection's looks, each at its stage
    case timeline       // a collection's steps, counted back from a deadline

    public var label: String {
        switch self {
        case .heading: return "Heading"
        case .text: return "Text"
        case .image: return "Image"
        case .video: return "Video"
        case .measurements: return "Measurements"
        case .attachment: return "Attachment"
        case .link: return "Link"
        case .divider: return "Divider"
        case .table: return "Table"
        case .patternCard: return "Pattern card"
        case .sewing: return "Sewing order"
        case .looks: return "Looks board"
        case .timeline: return "Timeline"
        }
    }
}

public enum AssetKind: String, Codable, CaseIterable, Sendable {
    case pdf, image, video, word, audio, other
}

/// A grouping in the sidebar — a course, a module, a piece of work in progress.
/// Deleting one never deletes its handouts; they simply stop belonging to it.
@Model
public final class Project {
    public var id: UUID = UUID()
    public var name: String = ""
    /// An SF Symbol name shown beside it in the sidebar.
    public var symbol: String = "folder"
    public var order: Int = 0
    public var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Handout.project)
    public var handouts: [Handout]? = []

    /// The references filed here. It has to exist even though nothing reads it:
    /// iCloud refuses to sync a one-way link, and without this the whole library
    /// silently stayed on one device.
    @Relationship(deleteRule: .nullify, inverse: \ReferenceItem.project)
    public var references: [ReferenceItem]? = []

    public init(name: String, symbol: String = "folder", order: Int = 0) {
        self.id = UUID()
        self.name = name
        self.symbol = symbol
        self.order = order
        self.createdAt = Date()
    }

    /// What the sidebar shows beside a project. Trashed handouts are not counted:
    /// as far as the user is concerned they have left the project.
    public var handoutCount: Int {
        (handouts ?? []).filter { $0.deletedAt == nil }.count
    }

    /// Symbols offered when making or renaming a project. The catalogue lives in
    /// ProjectSymbols so the picker can show it grouped; this stays as the flat list
    /// for anything that just needs "is this a symbol we offer?".
    public static var symbolChoices: [String] { ProjectSymbols.all }
}

@Model
public final class Handout {
    public var id: UUID = UUID()
    public var title: String = ""
    public var courseName: String?
    public var tags: [String] = []
    public var originRaw: String = HandoutOrigin.created.rawValue
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var isFavorite: Bool = false
    /// When this was moved to the Trash, and nil while it is in the library. Optional
    /// so the store stays CloudKit-safe, and so anything written before the Trash
    /// existed reads as not deleted.
    public var deletedAt: Date?
    /// Flattened text of every block, kept current on save so search is one predicate
    /// rather than a walk over all blocks.
    public var searchIndex: String = ""
    /// The untouched file this handout came from, if any.
    public var sourceAssetID: UUID?
    /// Arrived from another app (a PDF shared to Toile) and not yet filed. Shown in
    /// the Inbox until it is dragged to a section or a project.
    public var inInbox: Bool = false
    /// The project it is filed under, if any.
    public var project: Project?

    @Relationship(deleteRule: .cascade, inverse: \Block.handout)
    public var blocks: [Block]? = []

    public init(title: String = "", origin: HandoutOrigin = .created, courseName: String? = nil) {
        self.id = UUID()
        self.title = title
        self.originRaw = origin.rawValue
        self.courseName = courseName
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    public var origin: HandoutOrigin {
        get { HandoutOrigin(rawValue: originRaw) ?? .created }
        set { originRaw = newValue.rawValue }
    }

    public var orderedBlocks: [Block] {
        (blocks ?? []).sorted { $0.order < $1.order }
    }

    /// Rebuilds the search text. Call after editing blocks, before saving.
    public func reindex() {
        var parts: [String] = [title]
        if let course = courseName { parts.append(course) }
        parts.append(contentsOf: tags)
        for block in orderedBlocks {
            if let t = block.text, !t.isEmpty { parts.append(t) }
            if let sheet = block.sheet {
                parts.append(contentsOf: sheet.rows.map(\.label))
                parts.append(contentsOf: sheet.rows.compactMap(\.note))
            }
            if let caption = block.caption, !caption.isEmpty { parts.append(caption) }
            if let table = block.table { parts.append(table.plainText) }
            if let card = block.card { parts.append(card.plainText) }
            if let link = block.urlString, !link.isEmpty { parts.append(link) }
        }
        let rebuilt = parts.joined(separator: "\n")
        // Only count as an edit if something actually changed. Opening a handout
        // rebuilds its index, and stamping a new date for that would quietly reorder
        // a list sorted by last modified — reading is not editing.
        guard rebuilt != searchIndex else { return }
        searchIndex = rebuilt
        updatedAt = Date()
    }
}

@Model
public final class Block {
    public var id: UUID = UUID()
    public var order: Int = 0
    public var kindRaw: String = BlockKind.text.rawValue
    /// Body text for heading and text blocks.
    public var text: String?
    /// Caption shown under an image, video or attachment.
    public var caption: String?
    /// The file this block shows, for image, video and attachment blocks.
    public var assetID: UUID?
    /// An encoded MeasurementSheet, for measurement blocks.
    public var sheetData: Data?
    /// The address, for link blocks.
    public var urlString: String?
    /// Formatted text, for text blocks. `text` keeps a plain copy for search.
    public var richTextData: Data?
    /// When set, this measurement sheet is published to its project under this name,
    /// and other handouts in the same project can reference its rows.
    public var sharedName: String?
    /// An encoded TableData, for table blocks.
    public var tableData: Data?
    /// An encoded PatternCard, for pattern card blocks.
    public var cardData: Data?
    /// The garment a sewing block shows; the same one is in the Sewing section, so
    /// ticking a step in either place ticks it in both.
    public var sewingID: UUID?
    /// An encoded LooksBoard, for looks board blocks.
    public var looksData: Data?
    /// An encoded CollectionTimeline, for timeline blocks.
    public var timelineData: Data?

    public var handout: Handout?

    public init(kind: BlockKind, order: Int) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.order = order
    }

    public var kind: BlockKind {
        get { BlockKind(rawValue: kindRaw) ?? .text }
        set { kindRaw = newValue.rawValue }
    }

    /// The measurement sheet, decoded. Setting it encodes straight back.
    public var url: URL? { urlString.flatMap(URL.init(string:)) }

    /// The block's formatted text. Reading falls back to the plain `text` so a block
    /// written before formatting existed still opens with its words intact.
    public var richText: AttributedString {
        get {
            if let data = richTextData, let decoded = RichText.decode(data) { return decoded }
            return RichText.upgrade(plain: text)
        }
        set {
            richTextData = RichText.encode(newValue)
            text = RichText.plainText(newValue)
        }
    }

    /// The pattern card, decoded. Setting it encodes straight back.
    public var card: PatternCard? {
        get { cardData.flatMap(PatternCard.decode) }
        set { cardData = newValue?.encoded() }
    }

    /// The timeline, decoded. Setting it encodes straight back.
    public var timeline: CollectionTimeline? {
        get { timelineData.flatMap(CollectionTimeline.decode) }
        set { timelineData = newValue?.encoded() }
    }

    /// The looks board, decoded. Setting it encodes straight back.
    public var looks: LooksBoard? {
        get { looksData.flatMap(LooksBoard.decode) }
        set { looksData = newValue?.encoded() }
    }

    /// The table, decoded. Setting it encodes straight back.
    public var table: TableData? {
        get { tableData.flatMap(TableData.decode) }
        set { tableData = newValue?.encoded() }
    }

    public var sheet: MeasurementSheet? {
        get {
            guard let data = sheetData else { return nil }
            return try? JSONDecoder().decode(MeasurementSheet.self, from: data)
        }
        set {
            sheetData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }
}

@Model
public final class Asset {
    public var id: UUID = UUID()
    /// Path relative to the library root, so the record survives the container
    /// path changing between devices.
    public var relativePath: String = ""
    public var originalFilename: String = ""
    public var kindRaw: String = AssetKind.other.rawValue
    public var contentType: String?
    public var byteSize: Int = 0
    public var addedAt: Date = Date()
    /// Transcribed speech, for videos, so searching finds what was said in a tutorial.
    public var transcript: String?
    public var durationSeconds: Double?

    public init(relativePath: String, originalFilename: String, kind: AssetKind,
                contentType: String? = nil, byteSize: Int = 0) {
        self.id = UUID()
        self.relativePath = relativePath
        self.originalFilename = originalFilename
        self.kindRaw = kind.rawValue
        self.contentType = contentType
        self.byteSize = byteSize
        self.addedAt = Date()
    }

    public var kind: AssetKind {
        get { AssetKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
}

/// A drawing reference: an image kept to look at, with a note about why.
@Model
public final class ReferenceItem {
    public var id: UUID = UUID()
    public var title: String = ""
    public var note: String?
    public var tags: [String] = []
    /// The image in the library. The file itself lives in Originals, untouched.
    public var assetID: UUID?
    public var project: Project?
    public var addedAt: Date = Date()
    public var isFavorite: Bool = false
    /// When this was moved to the Trash. The image itself never moves.
    public var deletedAt: Date?

    public init(title: String, assetID: UUID? = nil) {
        self.id = UUID()
        self.title = title
        self.assetID = assetID
        self.addedAt = Date()
    }

    /// Everything worth matching a search against.
    public var searchText: String {
        ([title, note ?? ""] + tags).joined(separator: " ")
    }
}

public enum ReadLaterKind: String, Codable, CaseIterable, Sendable {
    case article, video, other
}

/// Where a saved link lives. Links shared from other apps start in the Inbox and
/// are filed by dragging them onto a section.
public enum LinkPlace: String, Codable, CaseIterable, Sendable {
    case inbox, readLater, tutorials
}

@Model
public final class ReadLaterItem {
    public var id: UUID = UUID()
    public var title: String = ""
    public var urlString: String?
    public var kindRaw: String = ReadLaterKind.article.rawValue
    public var note: String?
    public var addedAt: Date = Date()
    public var isDone: Bool = false
    /// Set when the thing to watch is a file you brought in rather than a link.
    public var assetID: UUID?
    /// When this was moved to the Trash.
    public var deletedAt: Date?
    /// Where it is filed. Nil for links saved before the Inbox existed, which were
    /// all in To Read & Watch.
    public var placeRaw: String?

    public init(title: String, urlString: String? = nil, kind: ReadLaterKind = .article) {
        self.id = UUID()
        self.title = title
        self.urlString = urlString
        self.kindRaw = kind.rawValue
        self.addedAt = Date()
    }

    public var kind: ReadLaterKind {
        get { ReadLaterKind(rawValue: kindRaw) ?? .article }
        set { kindRaw = newValue.rawValue }
    }

    public var url: URL? { urlString.flatMap(URL.init(string:)) }

    public var place: LinkPlace {
        get { placeRaw.flatMap(LinkPlace.init(rawValue:)) ?? .readLater }
        set { placeRaw = newValue.rawValue }
    }

    /// Files the link somewhere. A link moved into Tutorials is something to watch.
    public func file(in place: LinkPlace) {
        self.place = place
        if place == .tutorials { kind = .video }
    }

    /// True while the title is still the stand-in made from the address, so the real
    /// headline from the page should replace it.
    public var needsHeadline: Bool {
        guard let url else { return false }
        let t = title.trimmingCharacters(in: .whitespaces)
        return t.isEmpty || t == url.absoluteString || t == LinkDetection.suggestedTitle(for: url)
    }
}

/// Anything that can sit in the Trash instead of being destroyed outright. Deleting
/// in the app means `moveToTrash()`; the only real deletes left are "Delete
/// permanently" and "Empty Trash".
public protocol Trashable: AnyObject {
    var deletedAt: Date? { get set }
}

public extension Trashable {
    /// Read this in Swift, never inside a `#Predicate`: a predicate can only see
    /// stored properties, so queries must test `deletedAt == nil` themselves.
    var isTrashed: Bool { deletedAt != nil }

    func moveToTrash() { deletedAt = Date() }
    func putBack() { deletedAt = nil }
}

extension Handout: Trashable {}
extension ReferenceItem: Trashable {}
extension ReadLaterItem: Trashable {}

public enum ToileSchema {
    public static let models: [any PersistentModel.Type] = [
        Handout.self, Block.self, Asset.self, ReadLaterItem.self, Project.self,
        ReferenceItem.self, BlockTemplate.self, SewingOrder.self
    ]
}
