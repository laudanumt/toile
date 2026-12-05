import SwiftUI
import SwiftData
import PDFKit
import ImageIO
import AVFoundation

// MARK: - List or gallery

/// How a list of handouts or links is shown: rows, or a grid of cards as in Notes
/// and Files. Chosen in the sort menu, separately for each section and project.
public enum ListViewMode: String, CaseIterable, Identifiable, Sendable {
    case list, gallery

    public var id: String { rawValue }
    public var title: String { self == .list ? "List" : "Gallery" }
    public var symbol: String { self == .list ? "list.bullet" : "square.grid.2x2" }
}

/// Every place's choice kept in one stored string ("handouts=gallery;inbox=list"),
/// so a new project needs no setting of its own until it is changed.
public enum ListViewModes {
    public static let storageKey = "listViewModes"

    public static func mode(for key: String, in raw: String) -> ListViewMode {
        for pair in raw.split(separator: ";") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2, parts[0] == key { return ListViewMode(rawValue: String(parts[1])) ?? .list }
        }
        return .list
    }

    public static func setting(_ mode: ListViewMode, for key: String, in raw: String) -> String {
        var pairs = raw.split(separator: ";").map(String.init).filter { !$0.hasPrefix(key + "=") }
        // List is the default, so only a gallery needs remembering.
        if mode != .list { pairs.append("\(key)=\(mode.rawValue)") }
        return pairs.joined(separator: ";")
    }
}

// MARK: - Thumbnails

/// What a card shows at its top: a picture from the handout, the first page of its
/// PDF, or, when it has neither, the drawn icon for the kind of page it is.
public enum CardPicture: Equatable {
    case image(URL, cacheKey: String)
    case pdf(URL, cacheKey: String)
    case kind(HandoutKind)
}

/// Made pictures, kept while the app runs so scrolling back is instant.
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, CGImageBox>()
    final class CGImageBox { let image: CGImage; init(_ image: CGImage) { self.image = image } }

    func image(_ key: String) -> CGImage? { cache.object(forKey: key as NSString)?.image }
    func store(_ image: CGImage, _ key: String) { cache.setObject(CGImageBox(image), forKey: key as NSString) }
}

public enum HandoutThumbnail {

    /// Works out the picture on the main thread, where the records live; drawing it
    /// happens elsewhere.
    @MainActor
    public static func picture(for handout: Handout, library: LibraryStore, context: ModelContext) -> CardPicture {
        let blocks = handout.orderedBlocks
        func asset(_ id: UUID?) -> Asset? {
            guard let id else { return nil }
            return try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
        }
        // The first picture on the page, then a pattern card's flat sketch.
        for block in blocks {
            if block.kind == .image, let a = asset(block.assetID) {
                return .image(library.url(forRelativePath: a.relativePath), cacheKey: a.relativePath)
            }
            if block.kind == .patternCard, let a = asset(block.card?.flatSketch) {
                return .image(library.url(forRelativePath: a.relativePath), cacheKey: a.relativePath)
            }
        }
        // Then the first page of the first PDF.
        for block in blocks where block.kind == .attachment {
            if let a = asset(block.assetID), a.kind == .pdf {
                return .pdf(library.url(forRelativePath: a.relativePath), cacheKey: a.relativePath)
            }
        }
        // What kind of page it is is worked out in one place, HandoutKind, so a
        // card and a list row never disagree about what they are looking at.
        return .kind(handout.kind)
    }

    /// Draws the picture away from the main thread. Returns nil for a symbol, or for
    /// a file that is not on this device yet.
    static func render(_ picture: CardPicture, maxPixel: CGFloat) async -> CGImage? {
        switch picture {
        case .kind: return nil
        case .image(let url, let key), .pdf(let url, let key):
            let cacheKey = "\(key)@\(Int(maxPixel))"
            if let hit = ThumbnailCache.shared.image(cacheKey) { return hit }
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            let isPDF: Bool = { if case .pdf = picture { return true } else { return false } }()
            let made = await Task.detached(priority: .utility) { () -> CGImage? in
                isPDF ? pdfFirstPage(url, maxPixel: maxPixel) : downsampled(url, maxPixel: maxPixel)
            }.value
            if let made { ThumbnailCache.shared.store(made, cacheKey) }
            return made
        }
    }

    private static func downsampled(_ url: URL, maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func pdfFirstPage(_ url: URL, maxPixel: CGFloat) -> CGImage? {
        guard let page = PDFDocument(url: url)?.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        let scale = maxPixel / max(bounds.width, bounds.height, 1)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let thumb = page.thumbnail(of: size, for: .mediaBox)
        #if os(iOS)
        return thumb.cgImage
        #else
        return thumb.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}

// MARK: - Cards

/// The picture area every card shares: rounded, on the card colour, the picture
/// filling it or, when there is none, what the card is instead.
struct CardArtwork: View {
    /// What fills the space when there is no picture to show.
    enum Fallback: Equatable {
        /// A handout's own drawn icon.
        case kind(HandoutKind)
        /// A plain symbol, for cards that are not handouts.
        case symbol(String)
    }

    let image: CGImage?
    var fallback: Fallback = .kind(.document)
    var aspect: CGFloat = 3.0 / 4.0
    var fill = true
    let isSelected: Bool

    var body: some View {
        Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                } else {
                    switch fallback {
                    case .kind(let kind):
                        // Its own icon, at the size it reads at, rather than a grey
                        // glyph that says only "a page".
                        Image(kind.iconAsset)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 44, height: 44)
                    case .symbol(let name):
                        Image(systemName: name)
                            .font(.system(size: 34, weight: .regular))
                            .foregroundStyle(Color.secondary.opacity(0.45))
                    }
                }
            }
            .background(DS.Palette.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                                  lineWidth: isSelected ? 2.5 : 1)
            }
    }
}

/// One handout as a card: its picture, its title, and the date it last changed.
public struct HandoutCard: View {
    let handout: Handout
    let library: LibraryStore
    let isSelected: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.displayScale) private var displayScale
    @State private var picture: CardPicture = .kind(.document)
    @State private var image: CGImage?

    public init(handout: Handout, library: LibraryStore, isSelected: Bool) {
        self.handout = handout
        self.library = library
        self.isSelected = isSelected
    }

    private var kind: HandoutKind {
        if case .kind(let kind) = picture { return kind }
        return .document
    }

    private var isPDF: Bool { if case .pdf = picture { return true } else { return false } }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardArtwork(image: image, fallback: .kind(kind), fill: !isPDF, isSelected: isSelected)
            Text(handout.title.isEmpty ? "Untitled" : handout.title)
                .font(.toile(.subheadline).weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(handout.updatedAt.formatted(date: .abbreviated, time: .omitted))
                .font(.toile(.caption))
                .foregroundStyle(Color.secondary)
        }
        .contentShape(Rectangle())
        // Worked out again when the page changes, so a new picture shows up.
        .task(id: handout.updatedAt) {
            let next = HandoutThumbnail.picture(for: handout, library: library, context: context)
            picture = next
            switch next {
            case .image(_, let key), .pdf(_, let key):
                // A small file not yet on this device is fetched for its picture;
                // a large one waits until it is opened.
                if library.isUsingiCloud, !library.isDownloaded(key) {
                    try? await library.ensureDownloaded(key, timeout: 20)
                }
            case .kind: break
            }
            image = await HandoutThumbnail.render(next, maxPixel: 360 * max(displayScale, 1))
        }
    }
}

/// Handouts as a grid of cards: two across on an iPhone, more where there is room.
/// Tapping a card opens it; its menu is the same one the list rows have.
public struct HandoutGallery<Menu: View>: View {
    let handouts: [Handout]
    let library: LibraryStore
    let selectedID: UUID?
    let onOpen: (Handout) -> Void
    let menu: (Handout) -> Menu

    public init(handouts: [Handout], library: LibraryStore, selectedID: UUID?,
                onOpen: @escaping (Handout) -> Void, @ViewBuilder menu: @escaping (Handout) -> Menu) {
        self.handouts = handouts
        self.library = library
        self.selectedID = selectedID
        self.onOpen = onOpen
        self.menu = menu
    }

    public var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 230), spacing: 16, alignment: .top)],
                      alignment: .leading, spacing: 20) {
                ForEach(handouts, id: \.id) { handout in
                    Button { onOpen(handout) } label: {
                        HandoutCard(handout: handout, library: library, isSelected: selectedID == handout.id)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { menu(handout) }
                    .draggable("handout:\(handout.id.uuidString)")
                }
            }
            .padding(16)
        }
    }
}

/// A saved link as a card: the video's still for YouTube links, otherwise the
/// site's name on a quiet card, then the headline.
public struct LinkCard: View {
    let item: ReadLaterItem

    public init(item: ReadLaterItem) { self.item = item }

    private var host: String {
        (item.url?.host() ?? "").replacingOccurrences(of: "www.", with: "")
    }

    private var stillURL: URL? {
        guard let url = item.url, let id = LinkDetection.youTubeVideoID(in: url) else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
    }

    private var isVideo: Bool { item.url.map(LinkDetection.looksLikeVideo) ?? false }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay {
                    if let stillURL {
                        AsyncImage(url: stillURL) { phase in
                            if let image = phase.image {
                                image.resizable().aspectRatio(contentMode: .fill)
                            } else {
                                placeholder
                            }
                        }
                    } else {
                        placeholder
                    }
                }
                .background(DS.Palette.card)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                }
            Text(item.title)
                .font(.toile(.subheadline).weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(host)
                .font(.toile(.caption))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
        }
        .contentShape(Rectangle())
    }

    private var placeholder: some View {
        VStack(spacing: 6) {
            Image(systemName: isVideo ? "play.rectangle" : "globe")
                .font(.system(size: 28))
            Text(host).font(.toile(.caption)).lineLimit(1)
        }
        .foregroundStyle(Color.secondary.opacity(0.6))
        .padding(8)
    }
}

/// Links as a grid of cards. Tapping one opens it; its menu files or renames it.
public struct LinkGallery<Menu: View>: View {
    let items: [ReadLaterItem]
    let menu: (ReadLaterItem) -> Menu
    @Environment(\.openURL) private var openURL

    public init(items: [ReadLaterItem], @ViewBuilder menu: @escaping (ReadLaterItem) -> Menu) {
        self.items = items
        self.menu = menu
    }

    public var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 16, alignment: .top)],
                  alignment: .leading, spacing: 20) {
            ForEach(items, id: \.id) { item in
                Button { if let url = item.url { openURL(url) } } label: { LinkCard(item: item) }
                    .buttonStyle(.plain)
                    .contextMenu { menu(item) }
                    .draggable("link:\(item.id.uuidString)")
            }
        }
    }
}


/// A video file as a card: a still from early in the clip, its name and size. The
/// still is only made from a file already on this device; a large video is never
/// downloaded just to show its card.
public struct VideoFileCard: View {
    let asset: Asset
    let library: LibraryStore
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    public init(asset: Asset, library: LibraryStore) {
        self.asset = asset
        self.library = library
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardArtwork(image: image, fallback: .symbol("play.rectangle"),
                        aspect: 16.0 / 9.0, isSelected: false)
                .overlay {
                    if image != nil {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white, .black.opacity(0.35))
                    }
                }
            Text(asset.originalFilename)
                .font(.toile(.subheadline).weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(ByteCountFormatter.string(fromByteCount: Int64(asset.byteSize), countStyle: .file))
                .font(.toile(.caption))
                .foregroundStyle(Color.secondary)
        }
        .contentShape(Rectangle())
        .task(id: asset.id) {
            let maxPixel = 360 * max(displayScale, 1)
            let key = "video:\(asset.relativePath)@\(Int(maxPixel))"
            if let hit = ThumbnailCache.shared.image(key) { image = hit; return }
            guard library.isDownloaded(asset.relativePath) || !library.isUsingiCloud else { return }
            let url = library.url(forRelativePath: asset.relativePath)
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
            if let still = try? await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image {
                ThumbnailCache.shared.store(still, key)
                image = still
            }
        }
    }
}
