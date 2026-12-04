import Foundation
import CoreText
import SwiftUI

/// The app's typefaces, carried inside the package and registered at launch.
///
/// All are open-licence fonts that ship with the app rather than being borrowed
/// from the system: a font installed on one Mac is not on the iPhone, and a
/// missing family falls back silently to something else.
///
/// They are static instances cut from variable originals. Several of the variable
/// files default to Thin or ExtraLight, and asking for a weight at runtime is
/// unreliable, so each weight is pinned in its own file: Regular, a semibold that
/// answers to .bold(), and an italic where the family has one.
public enum ToileFonts {

    /// Fraunces, for the handout title.
    public static let heading = "Fraunces"

    /// One choice in the font setting.
    public struct BodyFont: Identifiable, Hashable, Sendable {
        /// What is saved in settings.
        public let id: String
        public let name: String
        /// nil means Apple's own system font.
        public let family: String?
        /// Some families have no tabular figures, so measurement columns will not
        /// line up as neatly. Worth knowing when choosing.
        public let hasTabularFigures: Bool
    }

    /// The fonts for everything except the handout title. Montserrat first, as the
    /// default; the rest are the sans-serifs PageMoss carries; the system font last.
    public static let bodyChoices: [BodyFont] = [
        .init(id: "montserrat", name: "Montserrat", family: "Montserrat", hasTabularFigures: true),
        .init(id: "onest", name: "Onest", family: "Onest", hasTabularFigures: true),
        .init(id: "manrope", name: "Manrope", family: "Manrope", hasTabularFigures: true),
        .init(id: "golos", name: "Golos Text", family: "Golos Text", hasTabularFigures: true),
        .init(id: "fira", name: "Fira Sans", family: "Fira Sans", hasTabularFigures: true),
        .init(id: "noto", name: "Noto Sans", family: "Noto Sans", hasTabularFigures: true),
        .init(id: "nunito", name: "Nunito", family: "Nunito", hasTabularFigures: false),
        .init(id: "system", name: "System (SF Pro)", family: nil, hasTabularFigures: true)
    ]

    /// Where the choice is saved.
    public static let bodyFontKey = "toileBodyFont"
    /// The font the app starts in, on every device.
    public static let defaultBodyFont = "fira"

    /// Fira Sans became the default after other fonts had been tried. Move everyone
    /// to it once; a font chosen in Settings after that is kept.
    public static func adoptFiraOnce() {
        let flag = "toileAdoptedFiraDefault"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        UserDefaults.standard.set(defaultBodyFont, forKey: bodyFontKey)
        UserDefaults.standard.set(true, forKey: flag)
    }

    /// The handout title: "sans" is the body font in semibold, the way Things sets
    /// its titles in the same family as everything else; "fraunces" is the serif.
    public static let titleFontKey = "toileTitleFont"

    public static var titleUsesFraunces: Bool {
        UserDefaults.standard.string(forKey: titleFontKey) == "fraunces"
    }

    public static var currentBody: BodyFont {
        let saved = UserDefaults.standard.string(forKey: bodyFontKey) ?? defaultBodyFont
        return bodyChoices.first { $0.id == saved } ?? bodyChoices[0]
    }

    private static var registered = false

    /// Call once, before any view is built. Registers every font in the bundle, so
    /// adding a file is all it takes to make a family available.
    public static func register() {
        guard !registered else { return }
        registered = true
        for url in Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            // .process keeps the font to this app rather than installing it system-wide.
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

public extension Font {

    /// The app's type scale: everything in the body font chosen in Settings, with the
    /// handout title in its semibold, or in Fraunces if that is chosen instead.
    static func toile(_ style: Font.TextStyle) -> Font {
        let size = size(for: style)
        if style == .largeTitle {
            if ToileFonts.titleUsesFraunces {
                return .custom(ToileFonts.heading, size: size, relativeTo: style)
            }
            guard let family = ToileFonts.currentBody.family else {
                return .system(size: size - 1, weight: .semibold)
            }
            // .bold() picks the family's semibold file, which is cut as its bold.
            return .custom(family, size: size - 1, relativeTo: style).bold()
        }
        guard let family = ToileFonts.currentBody.family else {
            return .system(size: size)
        }
        return .custom(family, size: size, relativeTo: style)
    }

    /// A touch smaller than Apple's defaults: most of these run wider than SF Pro,
    /// and the system numbers would push the measurement columns out of their width.
    private static func size(for style: Font.TextStyle) -> CGFloat {
        #if os(iOS)
        // iPhone and iPad: Apple's iOS sizes (body 17, footnote 13), a point under
        // where the font runs wider than SF Pro. The Mac scale below is built around a
        // 13-point body and reads far too small on a phone held at arm's length.
        switch style {
        case .largeTitle:   return 33
        case .title:        return 27
        case .title2:       return 21
        case .title3:       return 19
        case .headline:     return 16
        case .body:         return 16
        case .callout:      return 15
        case .subheadline:  return 14
        case .footnote:     return 12.5
        case .caption:      return 12
        case .caption2:     return 11
        @unknown default:   return 16
        }
        #else
        switch style {
        case .largeTitle:   return 25
        case .title:        return 20
        case .title2:       return 15.5
        case .title3:       return 13.5
        case .headline:     return 13
        case .body:         return 12.5
        case .callout:      return 12
        case .subheadline:  return 11.5
        case .footnote:     return 10.5
        case .caption:      return 10.5
        case .caption2:     return 10
        @unknown default:   return 12.5
        }
        #endif
    }
}
