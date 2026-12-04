import SwiftUI

/// Notes' Format panel, one for every device: on iPhone and iPad it takes the
/// keyboard's place, from the "Aa" above the keyboard; on the Mac it opens from a text
/// block's own Aa button. Every button acts on the block that was being typed in.
public struct FormatPanel: View {
    let formatter: TextFormatter
    let close: () -> Void
    /// Which colour row is showing in place of the style row, if any.
    @State private var picking: ColourKind?

    /// Changes with every edit, so a panel drawn in the keyboard's place redraws.
    let revision: Int

    public init(formatter: TextFormatter, revision: Int = 0, close: @escaping () -> Void) {
        self.formatter = formatter
        self.revision = revision
        self.close = close
        #if DEBUG
        // `-uiDemoColours`: open on the colour row, to check it in the simulator.
        if CommandLine.arguments.contains("-uiDemoColours") { _picking = State(initialValue: .colour) }
        #endif
    }

    public var body: some View {
        let state = formatter.state
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Format").font(.toile(.title3).bold())
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close")
            }

            // Heading, Subheading, Body: the current one is filled.
            HStack(spacing: 4) {
                ForEach(ParagraphStyle.allCases, id: \.self) { style in
                    Button { formatter.run(.paragraph(style)) } label: {
                        Text(style.title)
                            .font(label(for: style))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background {
                                if state.paragraph == style {
                                    Capsule().fill(Color.accentColor)
                                }
                            }
                            .foregroundStyle(state.paragraph == style ? Color.white : Color.primary)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Capsule().fill(Color.primary.opacity(0.07)))

            if let picking {
                // Notes' way: the colour row takes this row's place; a pick applies
                // and comes back.
                colourRow(picking, current: picking == .colour ? state.colour : state.highlight)
            } else {
                HStack(spacing: 8) {
                    segment {
                        toggle("bold", "Bold", on: state.bold) { formatter.run(.bold) }
                        toggle("italic", "Italic", on: state.italic) { formatter.run(.italic) }
                        toggle("underline", "Underline", on: state.underline) { formatter.run(.underline) }
                        toggle("strikethrough", "Strikethrough", on: state.strikethrough) { formatter.run(.strikethrough) }
                    }
                    segment {
                        colourButton(.highlight, current: state.highlight)
                        colourButton(.colour, current: state.colour)
                    }
                }
            }

            HStack(spacing: 8) {
                segment {
                    toggle("list.dash", "Dashed List", on: state.list == .dashed) { formatter.run(.list(.dashed)) }
                    toggle("list.bullet", "Bulleted List", on: state.list == .bulleted) { formatter.run(.list(.bulleted)) }
                    toggle("list.number", "Numbered List", on: state.list == .numbered) { formatter.run(.list(.numbered)) }
                }
                segment {
                    toggle("decrease.indent", "Decrease Indent", on: false) { formatter.run(.outdent) }
                        .disabled(state.indent == 0)
                    toggle("increase.indent", "Increase Indent", on: false) { formatter.run(.indent) }
                }
                segment {
                    toggle("text.quote", "Block Quote", on: state.quote) { formatter.run(.quote) }
                }
            }
        }
        .padding(16)
        .frame(minWidth: 320, maxWidth: 460)
    }

    private func label(for style: ParagraphStyle) -> Font {
        switch style {
        case .heading: return .toile(.title3).bold()
        case .subheading: return .toile(.body).bold()
        case .body: return .toile(.body)
        }
    }

    /// A rounded group of buttons, like the panel's pills in Notes.
    private func segment<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 0) { content() }
            .background(Capsule().fill(Color.primary.opacity(0.07)))
            .clipShape(Capsule())
    }

    private func toggle(_ symbol: String, _ name: String, on: Bool,
                        _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .frame(minWidth: 44)
                .background(on ? Color.accentColor.opacity(0.25) : Color.clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(name)
    }

    enum ColourKind { case colour, highlight }

    /// The highlighter or the colour dot. The dot always shows the colour in force;
    /// the highlighter's stroke shows the highlight in force.
    private func colourButton(_ kind: ColourKind, current: TextPalette?) -> some View {
        Button { withAnimation(.snappy) { picking = kind } } label: {
            Group {
                if kind == .colour {
                    Circle()
                        .fill(current?.color ?? Color.primary)
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: "highlighter")
                        .font(.body.weight(.medium))
                        .foregroundStyle(current?.color ?? Color.primary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .frame(minWidth: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind == .colour ? "Text Colour" : "Highlight")
        .help(kind == .colour ? "Text Colour" : "Highlight")
    }

    /// No colour, then the palette. The one in force has a ring.
    private func colourRow(_ kind: ColourKind, current: TextPalette?) -> some View {
        HStack(spacing: 0) {
            swatch(nil, selected: current == nil, kind: kind)
            ForEach(TextPalette.allCases) { colour in
                swatch(colour, selected: current == colour, kind: kind)
            }
        }
        .padding(.horizontal, 6)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
    }

    private func swatch(_ colour: TextPalette?, selected: Bool, kind: ColourKind) -> some View {
        Button {
            formatter.run(kind == .colour ? .colour(colour) : .highlight(colour))
            withAnimation(.snappy) { picking = nil }
        } label: {
            ZStack {
                if let colour {
                    Circle().fill(kind == .colour ? colour.color : colour.highlight)
                } else {
                    // None: the default text colour, or no highlight.
                    Image(systemName: "slash.circle")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Color.secondary)
                }
            }
            .frame(width: 28, height: 28)
            .padding(4)
            .overlay {
                if selected { Circle().strokeBorder(Color.primary, lineWidth: 2) }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(colour?.title ?? (kind == .colour ? "Default Colour" : "No Highlight"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The Format menu: the panel's commands with Notes' shortcuts, for the Mac and for
/// a keyboard on the iPad. They act on the text block being typed in.
public struct FormatCommands: Commands {
    @FocusedValue(\.textFormatter) private var formatter

    public init() {}

    public var body: some Commands {
        CommandGroup(replacing: .textFormatting) {
            Group {
                item("Heading", .paragraph(.heading), "h", [.command, .shift])
                item("Subheading", .paragraph(.subheading), "j", [.command, .shift])
                item("Body", .paragraph(.body), "b", [.command, .shift])
                Divider()
                item("Bold", .bold, "b", .command)
                item("Italic", .italic, "i", .command)
                item("Underline", .underline, "u", .command)
                item("Strikethrough", .strikethrough, "x", [.command, .shift])
                Divider()
            }
            Group {
                item("Dashed List", .list(.dashed), "8", [.command, .shift])
                item("Bulleted List", .list(.bulleted), "7", [.command, .shift])
                item("Numbered List", .list(.numbered), "9", [.command, .shift])
                Divider()
                item("Increase Indent", .indent, "]", .command)
                item("Decrease Indent", .outdent, "[", .command)
                item("Block Quote", .quote, "'", .command)
            }
        }
    }

    private func item(_ title: String, _ action: FormatAction,
                      _ key: KeyEquivalent, _ modifiers: EventModifiers) -> some View {
        Button(title) { formatter?.run(action) }
            .keyboardShortcut(key, modifiers: modifiers)
            .disabled(formatter == nil)
    }
}
