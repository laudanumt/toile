import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One set of measurements and pieces for every window, so a screen cannot drift
/// out of line with the others. Following Apple's guidance: align to shared
/// edges, group with space rather than boxes, keep controls visually apart from
/// content, and let rows grow with the text instead of clipping it.
public enum DS {

    /// The only gaps used anywhere. Pick the nearest; never a one-off number.
    public enum Space {
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 8
        public static let m: CGFloat = 12
        public static let l: CGFloat = 16
        public static let xl: CGFloat = 24
    }

    public enum Radius {
        /// Fields, chips' neighbours, small wells.
        public static let control: CGFloat = 6
        /// Cards, tiles, grouped blocks such as a measurement sheet.
        public static let card: CGFloat = 10
    }

    /// Inset from the pane edge to content, on every page and in every list grid.
    public static let pageMargin: CGFloat = 24
    /// The same inset where space is tight: Apple's 16-point margin on a phone.
    public static let compactPageMargin: CGFloat = 16

    /// THE RULE FOR EVERY SCREEN SIZE. Apple's size classes, measured on the space a
    /// page really has (so an iPad in Split View or a narrow Mac window counts too):
    ///  - Below this width a page is *compact*, and `isCompactWidth` is true in its
    ///    environment.
    ///  - Nothing inside a page may have a fixed width that only fits a wide page.
    ///    A compact layout lets names wrap, narrows number fields, moves secondary
    ///    things (figures, formula hints) out of the row, and puts a header's
    ///    controls on a second line instead of pushing them off the screen.
    ///  - Pages never scroll sideways.
    /// A new block follows this by reading `isCompactWidth`, not the device.
    public static let compactWidth: CGFloat = 600

    /// Fields for numbers: wide enough for "12 5/8" on a page with room, narrower
    /// on a phone.
    public static func numberFieldWidth(compact: Bool) -> CGFloat { compact ? 84 : 110 }
    /// Text pages stop growing here, so lines stay readable in a wide window.
    public static let readableWidth: CGFloat = 760
    /// Inner padding of sheets and the Settings window.
    public static let sheetPadding: CGFloat = 20

    /// The app's two surface colours, each set once here and used everywhere, so no
    /// screen can drift to its own shade.
    public enum Palette {
        /// Behind everything: pages, lists, the home screen. A soft grey-green
        /// (#EEF0EF) in light mode; the system's own background in dark mode.
        public static let background = Color(light: Color(red: 0xEE / 255, green: 0xF0 / 255, blue: 0xEF / 255),
                                              dark: systemBackground)
        /// Cards and blocks that sit on the background: white in light mode, so they
        /// read as raised, as on Apple's grouped screens.
        public static let card = Color(light: .white, dark: darkCard)
        /// Behind the sidebar on iPad: a warm paper tone, a shade off the grey-green
        /// of the pages beside it, so the two columns read as different surfaces
        /// without a line between them. Dark mode keeps the plain background.
        public static let sidebar = Color(light: Color(red: 0xF5 / 255, green: 0xF1 / 255, blue: 0xE8 / 255),
                                          dark: systemBackground)
        /// The band behind a heading row inside a table. A shade lighter than the
        /// sidebar in light mode, so the two warm tones read as one family rather
        /// than a near miss. In dark mode a warm brown-grey, lifted off the dark
        /// card rather than the cream, which would glare.
        public static let tableHeading = Color(light: Color(red: 0xF2 / 255, green: 0xEE / 255, blue: 0xE4 / 255),
                                               dark: Color(red: 0x3A / 255, green: 0x35 / 255, blue: 0x2C / 255))
        /// The words on that band: a muted warm grey, dark enough to read as a
        /// label and quiet enough not to compete with the figures below it.
        public static let headingLabel = Color(light: Color(red: 0x6B / 255, green: 0x62 / 255, blue: 0x52 / 255),
                                               dark: Color(red: 0xC9 / 255, green: 0xBF / 255, blue: 0xAC / 255))

        #if os(iOS)
        private static let systemBackground = Color(uiColor: .systemBackground)
        private static let darkCard = Color(uiColor: .secondarySystemGroupedBackground)
        #else
        private static let systemBackground = Color(nsColor: .windowBackgroundColor)
        private static let darkCard = Color.white.opacity(0.06)
        #endif
    }
}

extension Color {
    /// A colour that follows light and dark mode.
    init(light: Color, dark: Color) {
        #if os(iOS)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(dark) : NSColor(light)
        })
        #endif
    }
}

extension View {
    /// A list row with no card of its own: it sits straight on the page colour, as
    /// the home screen does. A List can't hand this to its rows (a row background
    /// only takes effect on the row itself), so every row in a Toile list carries
    /// it. A selected row still shows a soft highlight, for iPad and the Mac,
    /// where a selection stays on screen beside what it opened.
    public func toileRow(selected: Bool = false) -> some View {
        #if os(iOS)
        listRowBackground(selected ? Color(uiColor: .systemGray5) : Color.clear)
        #else
        self
        #endif
    }

    /// Puts the app background behind a screen and its lists. Lists draw their own
    /// background unless told not to, so that is switched off for everything inside.
    public func toileBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(DS.Palette.background)
    }
}

// MARK: - page

/// A detail page: a centred column at a readable width, content lined up on its
/// leading edge, the same margin on every page.
public struct PageColumn<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    @State private var visibleHeight: CGFloat = 0
    @State private var visibleWidth: CGFloat = 1000

    private var compact: Bool { visibleWidth < DS.compactWidth }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.l) { content }
                // Each block keeps the height its own content needs; without this the
                // stretched page below would hand its spare room to the text blocks.
                .fixedSize(horizontal: false, vertical: true)
                .padding(compact ? DS.compactPageMargin : DS.pageMargin)
                .environment(\.isCompactWidth, compact)
                .frame(maxWidth: DS.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                // The page reaches the bottom of the window even when it is short, so
                // a click anywhere off the blocks lands on the page itself. A minimum,
                // not a fixed height: blocks still take only the room their words need.
                .frame(minHeight: visibleHeight, alignment: .top)
                .contentShape(Rectangle())
                // Clicking the page, not a block, puts the cursor away, the way
                // clicking the margin of a document does.
                .onTapGesture { endEditing() }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: {
            visibleHeight = $0.height
            visibleWidth = $0.width
        }
        // Pages never scroll sideways; anything too wide wraps or narrows instead.
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(DS.Palette.background)
        .keyboardDismissal()
    }
}

extension View {
    /// The one rule for putting the keyboard away on iPhone and iPad, the way Notes
    /// does: drag the page, from anywhere, and the keyboard goes down at once; a tap
    /// on empty page space does the same. The page always gives a little under the
    /// finger, even when it is shorter than the screen, or a short page would never
    /// register the drag. There is no Done button: the bar above the keyboard only
    /// appears while a text block is being typed in, and then it holds just "Aa".
    public func keyboardDismissal() -> some View {
        #if os(iOS)
        modifier(KeyboardBar())
        #else
        self
        #endif
    }
}

#if os(iOS)
/// Opens the Format panel from anywhere, including UIKit's keyboard shortcuts bar,
/// which has no SwiftUI view of its own to hold the panel.
@MainActor @Observable
public final class FormatPanelRouter {
    public static let shared = FormatPanelRouter()
    /// The text block whose panel is open as a sheet (only when the keyboard swap
    /// below is not possible).
    public var panel: TextFormatter?
    /// The text block whose panel is showing where its keyboard was.
    public private(set) var swapped: TextFormatter?

    @ObservationIgnored private weak var textView: UITextView?

    /// Opens the panel the way Notes does: the text keeps the cursor, and with it
    /// any selection, and the panel takes the keyboard's place. Every button then
    /// acts on that selection, which stays highlighted.
    public func open(_ formatter: TextFormatter) {
        // Opening reads the text fresh; reports take over from the first change.
        formatter.reported = nil
        guard let view = FirstResponder.find() as? UITextView else {
            // Nothing has the keyboard: fall back to the panel as a sheet.
            panel = formatter
            endEditing()
            return
        }
        func panelView() -> some View {
            FormatPanel(formatter: formatter, revision: formatter.revision) { [weak self] in self?.close() }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        let host = UIHostingController(rootView: panelView())
        // The keyboard's area does not pick up changes on its own: hand it the new
        // state after every button.
        // One tick later: the text block's own state has settled by then.
        formatter.didChange = { [weak host] in
            DispatchQueue.main.async { host?.rootView = panelView() }
        }
        let input = UIInputView(frame: CGRect(x: 0, y: 0, width: view.window?.bounds.width ?? 390,
                                              height: 270),
                                inputViewStyle: .keyboard)
        input.allowsSelfSizing = false
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        input.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: input.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: input.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: input.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: input.safeAreaLayoutGuide.bottomAnchor)
        ])
        hosts[ObjectIdentifier(view)] = host
        view.inputView = input
        view.reloadInputViews()
        textView = view
        swapped = formatter
    }

    @ObservationIgnored private var hosts: [ObjectIdentifier: UIViewController] = [:]

    /// Puts the keyboard back. The text never lost the cursor, so the selection is
    /// exactly as it was.
    public func close() {
        swapped?.didChange = {}
        if let view = textView {
            view.inputView = nil
            view.reloadInputViews()
            hosts[ObjectIdentifier(view)] = nil
        }
        textView = nil
        swapped = nil
    }

    /// The text lost the cursor (the page was dragged, say): forget the panel, so
    /// the next tap in the text brings up the keyboard, not the panel.
    public func textLostFocus(_ formatter: TextFormatter) {
        guard swapped === formatter else { return }
        formatter.didChange = {}
        textView?.inputView = nil
        if let view = textView { hosts[ObjectIdentifier(view)] = nil }
        textView = nil
        swapped = nil
    }
}

/// The tools above the keyboard while a text block is being typed in.
///
/// iPhone: a Notes-style toolbar row (Format, bulleted list, numbered list, quote).
/// iPad: just "Aa", inside the keyboard's own shortcuts bar; nothing floats above it.
/// Apple only lets apps add to the shortcuts bar on iPad, so the two differ.
/// Number fields and other fields get no bar at all.
private struct KeyboardBar: ViewModifier {
    @FocusedValue(\.textFormatter) private var focused
    private let router = FormatPanelRouter.shared
    @State private var pageWidth: CGFloat = 360

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private func tool(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
            .scrollBounceBehavior(.always, axes: .vertical)
            .scrollDismissesKeyboard(.immediately)
            .toolbar {
                if isPhone, let focused, router.swapped == nil {
                    // One bar holding every tool, spread across the width, the way
                    // Notes lays out its keyboard tools.
                    ToolbarItem(placement: .keyboard) {
                        HStack(spacing: 0) {
                            tool("textformat", "Format") { router.open(focused) }
                            tool("list.bullet", "Bulleted List") { focused.run(.list(.bulleted)) }
                            tool("list.number", "Numbered List") { focused.run(.list(.numbered)) }
                            tool("text.quote", "Block Quote") { focused.run(.quote) }
                        }
                        .padding(.horizontal, 8)
                        .glassEffect(.regular.interactive(), in: Capsule())
                        // A toolbar sizes items to fit; the row asks for the page's
                        // width, less an inset from each screen edge.
                        .frame(width: max(200, pageWidth - 32))
                        // Floats clear of the keyboard, like Notes' bar.
                        .padding(.bottom, 8)
                    }
                    // Our own capsule, so the gap below it shows; the toolbar's shared
                    // one would sit right on the keyboard.
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            .sheet(item: Binding(get: { router.panel }, set: { router.panel = $0 })) { formatter in
                FormatPanel(formatter: formatter) {
                    router.panel = nil
                    formatter.refocus()
                }
                .presentationDetents([.height(250)])
                .presentationBackgroundInteraction(.enabled(upThrough: .height(250)))
                .presentationDragIndicator(.hidden)
            }
    }
}

/// iPad only: puts "Aa" at the start of the keyboard's shortcuts bar for the text
/// view being typed in. Called by a text block when it takes the cursor.
@MainActor
public enum KeyboardShortcutsBar {
    public static func install(for formatter: TextFormatter) {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        // SwiftUI hands the cursor to its UITextView a moment after focus changes.
        DispatchQueue.main.async {
            guard let view = FirstResponder.find() as? UITextView else { return }
            let item = UIBarButtonItem(image: UIImage(systemName: "textformat"),
                                       primaryAction: UIAction { [weak formatter] _ in
                guard let formatter else { return }
                FormatPanelRouter.shared.open(formatter)
            })
            item.accessibilityLabel = "Format"
            view.inputAssistantItem.leadingBarButtonGroups =
                [UIBarButtonItemGroup(barButtonItems: [item], representativeItem: nil)]
            view.reloadInputViews()
        }
    }
}

/// Finds whatever has the keyboard, the standard way: ask the responder chain.
@MainActor
private enum FirstResponder {
    private static weak var found: UIResponder?
    static func find() -> UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.toile_capture), to: nil, from: nil, for: nil)
        return found
    }
    fileprivate static func set(_ r: UIResponder) { found = r }
}

extension UIResponder {
    @objc fileprivate func toile_capture() { FirstResponder.set(self) }
}
#endif

extension EnvironmentValues {
    /// True where a page is narrow, as on a phone: see `DS.compactWidth`.
    @Entry public var isCompactWidth: Bool = false
}

/// Takes the keyboard focus off whatever field has it, so the cursor stops blinking
/// and any number being typed is committed.
@MainActor
public func endEditing() {
    #if os(macOS)
    NSApp.keyWindow?.makeFirstResponder(nil)
    #else
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    #endif
}

/// The big editable title at the top of a page.
public struct PageTitleField: View {
    @Binding var text: String
    let placeholder: String
    public init(_ placeholder: String = "Title", text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
    }
    public var body: some View {
        TextField(placeholder, text: $text)
            .font(.toile(.largeTitle))
            .textFieldStyle(.plain)
    }
}

// MARK: - lists

/// The one list row: a title, an optional quiet second line, optional icon in
/// front and controls behind. Every list in the app uses it, so rows line up and
/// have the same rhythm whichever section you are in.
public struct ListRow<Leading: View, Trailing: View>: View {
    let title: String
    let subtitle: String?
    let strike: Bool
    let leading: Leading
    let trailing: Trailing

    public init(_ title: String, subtitle: String? = nil, strike: Bool = false,
                @ViewBuilder leading: () -> Leading,
                @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.strike = strike
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: DS.Space.m) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.toile(.body))
                    .strikethrough(strike)
                    .lineLimit(2)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.toile(.caption))
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: DS.Space.s)
            trailing
        }
        .padding(.vertical, DS.Space.xs)
    }
}

public extension ListRow where Leading == EmptyView, Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, strike: Bool = false) {
        self.init(title, subtitle: subtitle, strike: strike, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

public extension ListRow where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, strike: Bool = false,
         @ViewBuilder leading: () -> Leading) {
        self.init(title, subtitle: subtitle, strike: strike, leading: leading, trailing: { EmptyView() })
    }
}

/// The small icon in front of a row, one size everywhere.
public extension DS {
    /// The home screen's section and project names, after Things: Apple's own face,
    /// semibold and a size up from body, so the list reads as a set of places rather
    /// than a page of text. It follows the reader's text size.
    static var homeRowTitle: Font { .system(.title3, weight: .semibold) }
    /// The count beside a name: the same face and size, regular, so it reads as
    /// quiet information rather than a second name.
    static var homeRowCount: Font { .system(.title3) }
}

public struct RowIcon: View {
    let name: String
    public init(_ name: String) { self.name = name }
    public var body: some View {
        Image(systemName: name)
            .font(.system(size: 14))
            .foregroundStyle(Color.secondary)
            .frame(width: 22)
    }
}

// MARK: - tiles

/// A picture in a grid: the whole image shown, never cropped, on a soft well of a
/// fixed shape, with its name underneath inside the same card. The selection ring
/// is drawn inside the card's edge so nothing overlaps it.
public struct MediaTile: View {
    let image: Image?
    let title: String
    let isSelected: Bool
    let badge: String?

    public init(image: Image?, title: String, isSelected: Bool, badge: String? = nil) {
        self.image = image
        self.title = title
        self.isSelected = isSelected
        self.badge = badge
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: DS.Radius.control)
                    .fill(Color.primary.opacity(0.04))
                    .aspectRatio(3/4, contentMode: .fit)
                    .overlay {
                        if let image {
                            image.resizable().scaledToFit().padding(DS.Space.s)
                        } else {
                            ProgressView()
                        }
                    }
                if let badge {
                    Image(systemName: badge)
                        .font(.system(size: 11))
                        .foregroundStyle(.yellow)
                        .padding(DS.Space.s)
                }
            }
            Text(title.isEmpty ? "Untitled" : title)
                .font(.toile(.caption))
                .lineLimit(1)
                .padding(.horizontal, DS.Space.xs)
        }
        .padding(DS.Space.s)
        .background(isSelected ? Color.accentColor.opacity(0.10) : Color.clear,
                    in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.card)
                .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: DS.Radius.card))
    }
}

// MARK: - sheets

/// Every sheet and small window: a title, its content, and the buttons at the
/// bottom on the trailing side, with the same padding and gaps throughout.
public struct SheetLayout<Content: View, Buttons: View>: View {
    let title: String
    let content: Content
    let buttons: Buttons

    public init(_ title: String, @ViewBuilder content: () -> Content,
                @ViewBuilder buttons: () -> Buttons) {
        self.title = title
        self.content = content()
        self.buttons = buttons()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            Text(title).font(.toile(.title3)).bold()
            content
            HStack(spacing: DS.Space.s) {
                Spacer()
                buttons
            }
            .padding(.top, DS.Space.xs)
        }
        .padding(DS.sheetPadding)
    }
}
