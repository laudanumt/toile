import Foundation

/// The icons offered when making or renaming a project.
///
/// Grouped rather than flat so the picker can show section headers: with this many
/// choices an undifferentiated grid is hard to scan, and the headers tell you where to
/// look rather than making you read every glyph.
///
/// Apple's catalogue has almost nothing drawn for garment making — no needle, no sewing
/// machine, no bolt of fabric — so some entries are symbols borrowed from elsewhere that
/// read correctly in context: a compass for drafting, a hexagon grid for weave, a washer
/// for fabric care. Every name here was checked against the SF Symbols catalogue, and
/// none is newer than SF Symbols 6 (iOS 18 / macOS 15), comfortably inside the iOS 26 and
/// macOS 26 floor this app targets. A name that does not exist renders as blank space, so
/// nothing may be added here on the strength of sounding plausible.
public enum ProjectSymbols {

    /// One section of the picker.
    public struct Group: Sendable {
        public let name: String
        public let symbols: [String]

        public init(name: String, symbols: [String]) {
            self.name = name
            self.symbols = symbols
        }
    }

    /// The twelve symbols the app shipped with are all still in here, so no project
    /// loses the icon it already has.
    public static let groups: [Group] = [
        Group(name: "Garments", symbols: [
            "tshirt",
            "jacket",
            "coat",
            "hanger",
            "shoe",
            "hat.cap",
            "hat.widebrim",
            "eyeglasses",
            "handbag.circle",   // the bare `handbag` does not exist; only the circled form
            "briefcase"
        ]),

        Group(name: "Pattern & drafting", symbols: [
            "pencil.and.ruler",
            "ruler",
            "compass.drawing",
            "angle",
            "line.diagonal",                // reads as a bias line
            "grid",
            "circle.grid.cross",            // a drafting grid with its centre lines
            "lines.measurement.horizontal",
            "lines.measurement.vertical",
            "figure.stand",                 // a fit model
            "figure.stand.dress",           // the nearest thing to a dress form
            "lasso"                         // tracing a pattern piece
        ]),

        Group(name: "Tools", symbols: [
            "scissors",
            "pencil",
            "pencil.tip",
            "paintbrush.pointed",
            "paintbrush",
            "highlighter",
            "eyedropper"
        ]),

        Group(name: "Materials & sourcing", symbols: [
            "swatchpalette",        // the closest match for fabric swatches
            "paintpalette",
            "circle.hexagongrid",   // reads as weave or texture
            "square.grid.3x3",
            "drop",                 // dye
            "leaf",                 // natural fibres
            "washer",               // fabric care and laundering
            "shippingbox",
            "storefront"            // suppliers
        ]),

        Group(name: "Study", symbols: [
            "book.closed",
            "book.pages",
            "graduationcap",
            "text.book.closed",
            "building.columns",         // museum and archive visits
            "scroll",
            "theatermasks",             // costume and dress history
            "doc.richtext",
            "list.bullet.clipboard"
        ]),

        Group(name: "General", symbols: [
            "folder",
            "archivebox",
            "tag",
            "star",
            "sparkles",
            "bookmark",
            "crown",
            "photo.on.rectangle.angled",    // lookbooks and shoots
            "camera",
            "person.2"                      // clients and fittings
        ])
    ]

    /// Flat order for anything that needs the whole set — validation, migration, or a
    /// picker that does not want sections.
    public static let all: [String] = groups.flatMap(\.symbols)
}

// MARK: - Verification notes
//
// Every one of the 57 names above was matched against the generated SF Symbols name
// catalogue for releases 1.0 through 6.0, so each one exists and each one is available on
// iOS 18 / macOS 15 or earlier. Names I could not fully verify: none.
//
// Worth a second look before shipping, not because the names are doubtful but because the
// drawings may not read the way the group implies on a 34pt tile:
//   - figure.stand.dress  — SF Symbols 6. A figure in a dress, standing in for a form.
//   - hat.widebrim        — SF Symbols 6.
//   - jacket, coat        — SF Symbols 6, and easy to confuse with each other at tile size.
//   - handbag.circle      — the only handbag in the catalogue is circled, so it carries a
//                           ring the other icons here do not have.
//   - swatchpalette       — drawn for colour swatches, used here for fabric.
//   - washer              — a washing machine, standing in for fabric care.
//
// Names deliberately left out because they do not exist, despite sounding like they
// should: sewing.machine, needle, needle.and.thread, thread.spool, mannequin, dress.form,
// fabric, pattern, hat (bare), handbag (bare), shirt, sock, glove, zipper, iron.
