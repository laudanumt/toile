import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// A piece of a document brought in from Word, before it becomes a Block.
/// Kept free of SwiftData so the conversion can be tested on its own.
public enum ImportedBlock: Equatable, Sendable {
    case heading(String, level: Int)
    case paragraph(String)
    case listItem(String)
    case image(Data)
}

public enum WordImportError: Error, LocalizedError {
    case notReadable(String)
    case unsupportedOnThisPlatform
    case empty

    public var errorDescription: String? {
        switch self {
        case .notReadable(let name): return "Could not read “\(name)”. Word files that are password-protected or corrupt cannot be opened."
        case .unsupportedOnThisPlatform: return "Word files can only be imported on a Mac."
        case .empty: return "That document had no text in it."
        }
    }
}

public struct WordImporter {

    /// What one paragraph of the document looks like once its styling is measured.
    public struct ParagraphStyleInfo: Equatable, Sendable {
        public let text: String
        public let pointSize: Double
        public let isBold: Bool
        /// Word's own list formatting shows up as a paragraph indent with a marker.
        public let isListItem: Bool

        public init(text: String, pointSize: Double, isBold: Bool, isListItem: Bool = false) {
            self.text = text
            self.pointSize = pointSize
            self.isBold = isBold
            self.isListItem = isListItem
        }
    }

    /// Decides what each paragraph becomes.
    ///
    /// Word's .docx structure does not survive Apple's text importer — a Heading 1 and a
    /// manually enlarged bold line arrive looking identical. So the kind is inferred from
    /// size and weight relative to the document's own body text, which is taken to be the
    /// most common point size. This is a heuristic and will occasionally be wrong; it errs
    /// toward calling something a paragraph, since a missed heading is easier to fix by
    /// hand than a body paragraph wrongly promoted.
    public static func classify(_ paragraphs: [ParagraphStyleInfo]) -> [ImportedBlock] {
        let bodySize = mostCommonSize(in: paragraphs)
        var out: [ImportedBlock] = []

        for p in paragraphs {
            let text = p.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            if p.isListItem {
                out.append(.listItem(text))
                continue
            }

            let ratio = bodySize > 0 ? p.pointSize / bodySize : 1
            // A heading is bigger than the body, or bold, short and unpunctuated —
            // the shape of a title rather than a sentence that happens to be emphasised.
            let looksLikeTitle = text.count <= 80 && !text.hasSuffix(".") && !text.hasSuffix(",")

            if ratio >= 1.45 {
                out.append(.heading(text, level: 1))
            } else if ratio >= 1.15 {
                out.append(.heading(text, level: 2))
            } else if p.isBold && looksLikeTitle {
                out.append(.heading(text, level: 3))
            } else {
                out.append(.paragraph(text))
            }
        }
        return out
    }

    /// The body size: the point size covering the most characters, not the most
    /// paragraphs, so a document with one long body and many short headings still
    /// reports the body correctly.
    public static func mostCommonSize(in paragraphs: [ParagraphStyleInfo]) -> Double {
        var weight: [Double: Int] = [:]
        for p in paragraphs where !p.text.trimmingCharacters(in: .whitespaces).isEmpty {
            weight[p.pointSize, default: 0] += p.text.count
        }
        guard let best = weight.max(by: { a, b in
            a.value == b.value ? a.key > b.key : a.value < b.value
        }) else { return 12 }
        return best.key
    }

    // MARK: reading the file

    #if canImport(AppKit)
    /// Reads a .docx (or .doc, .rtf) into blocks. macOS only — Apple's importer for
    /// Office formats does not exist on iOS, which is why ingest happens on the Mac.
    public static func read(contentsOf url: URL) throws -> [ImportedBlock] {
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.officeOpenXML
        ]

        let attributed: NSAttributedString
        do {
            attributed = try NSAttributedString(url: url, options: options, documentAttributes: nil)
        } catch {
            // Fall back to letting the system work the format out, which covers .rtf
            // and the older .doc.
            guard let guessed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) else {
                throw WordImportError.notReadable(url.lastPathComponent)
            }
            attributed = guessed
        }

        let blocks = convert(attributed)
        guard !blocks.isEmpty else { throw WordImportError.empty }
        return blocks
    }

    /// Walks an attributed string paragraph by paragraph, pulling out images as it goes.
    public static func convert(_ attributed: NSAttributedString) -> [ImportedBlock] {
        var paragraphs: [ParagraphStyleInfo] = []
        var images: [(index: Int, data: Data)] = []

        let full = NSRange(location: 0, length: attributed.length)
        let text = attributed.string as NSString

        text.enumerateSubstrings(in: full, options: .byParagraphs) { _, range, _, _ in
            guard range.length > 0 else { return }

            // An attachment is an image sitting on its own; record where it belongs.
            attributed.enumerateAttribute(.attachment, in: range, options: []) { value, _, _ in
                guard let attachment = value as? NSTextAttachment else { return }
                if let data = attachment.fileWrapper?.regularFileContents ?? attachment.contents {
                    images.append((paragraphs.count, data))
                }
            }

            var pointSize: Double = 12
            var isBold = false
            if let font = attributed.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont {
                pointSize = Double(font.pointSize)
                isBold = NSFontManager.shared.weight(of: font) >= 9
                    || font.fontDescriptor.symbolicTraits.contains(.bold)
            }

            var isListItem = false
            if let style = attributed.attribute(.paragraphStyle, at: range.location,
                                                effectiveRange: nil) as? NSParagraphStyle {
                isListItem = !style.textLists.isEmpty
            }

            let raw = text.substring(with: range)
            // Attachment characters would otherwise show up as a stray glyph.
            let cleaned = raw.replacingOccurrences(of: "\u{FFFC}", with: "")

            paragraphs.append(ParagraphStyleInfo(text: cleaned,
                                                 pointSize: pointSize,
                                                 isBold: isBold,
                                                 isListItem: isListItem))
        }

        var blocks = classify(paragraphs)

        // Put the images back where they were found, working from the end so the
        // earlier indices stay valid.
        for (index, data) in images.sorted(by: { $0.index > $1.index }) {
            let position = min(index, blocks.count)
            blocks.insert(.image(data), at: position)
        }
        return blocks
    }
    #else
    public static func read(contentsOf url: URL) throws -> [ImportedBlock] {
        throw WordImportError.unsupportedOnThisPlatform
    }
    #endif
}
