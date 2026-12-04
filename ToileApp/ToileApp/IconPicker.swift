import SwiftUI
import ToileCore

// MARK: - drawing an icon of either kind

extension Image {
    /// A project's icon, whichever kind it is: one of Toile's drawn icons
    /// ("icon.garment.pants") or an SF Symbol ("folder"). Works anywhere an Image
    /// does, menus and labels included.
    static func toileIcon(_ name: String) -> Image {
        ToileIcons.isDrawn(name) ? Image(name) : Image(systemName: name)
    }
}

/// A project's icon at a set size. Drawn icons keep their own colours; SF Symbols take
/// the colour and weight given, so both kinds sit side by side at the same size.
struct ToileIconView: View {
    let name: String
    var size: CGFloat = 20
    var symbolColor: Color = .accentColor

    var body: some View {
        if ToileIcons.isDrawn(name) {
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: name)
                .font(.system(size: size * 0.8))
                .foregroundStyle(symbolColor)
                .frame(width: size, height: size)
        }
    }
}

/// A menu row or label with a project's name and icon, for either kind of icon.
struct ToileIconLabel: View {
    let title: String
    let icon: String

    init(_ title: String, icon: String) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Label { Text(title) } icon: { Image.toileIcon(icon) }
    }
}

// MARK: - the picker

/// Choose an icon by searching or browsing: Toile's drawn garments, accessories and
/// tools first, then the SF Symbols. Searching matches titles and other names, so
/// "trousers" finds the pants and "dummy" finds the dress form.
struct IconPicker: View {
    @Binding var selection: String
    /// A fixed height for the grid, or nil to fill the space it is given.
    var height: CGFloat? = 260

    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 44), spacing: 8)]

    private struct Section: Identifiable {
        let title: String
        let names: [String]
        var id: String { title }
    }

    private var sections: [Section] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var result: [Section] = ToileIcon.Group.allCases.map { group in
            Section(title: group.rawValue,
                    names: ToileIcons.all.filter { $0.group == group && $0.matches(q) }.map(\.name))
        }
        for group in ProjectSymbols.groups {
            let names = q.isEmpty ? group.symbols : group.symbols.filter {
                $0.replacingOccurrences(of: ".", with: " ").contains(q)
                    || group.name.lowercased().contains(q)
            }
            // The symbols' own groups share names with the drawn ones ("Garments"),
            // so they are told apart as symbols.
            result.append(Section(title: "Symbols · \(group.name)", names: names))
        }
        return result.filter { !$0.names.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.secondary)
                TextField("Search icons", text: $query)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

            ScrollViewReader { proxy in
                ScrollView {
                    let found = sections
                    if found.isEmpty {
                        Text("No icon matches \u{201C}\(query)\u{201D}")
                            .font(.toile(.caption))
                            .foregroundStyle(Color.secondary)
                            .frame(maxWidth: .infinity, minHeight: 80)
                    }
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(found) { section in
                            SwiftUI.Section {
                                ForEach(section.names, id: \.self) { name in
                                    choice(name)
                                }
                            } header: {
                                // Small and grey, as Apple's own section headers are.
                                Text(section.title)
                                    .font(.toile(.footnote))
                                    .foregroundStyle(Color.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 10)
                                    .id("section:" + section.title)
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.bottom, 12)
                }
                .scrollDismissesKeyboard(.immediately)
                .frame(height: height)
                .frame(maxHeight: height == nil ? .infinity : nil)
                // The drawn icons always open at the top. Only a drawn icon further
                // down (an accessory or a tool) is scrolled to, lined up with its
                // section's header so no row starts cut in half. An SF Symbol is not
                // scrolled to: the sheet already shows the chosen icon large.
                .task {
                    guard ToileIcons.isDrawn(selection),
                          let section = sections.first(where: { $0.names.contains(selection) }),
                          section.id != sections.first?.id else { return }
                    proxy.scrollTo("section:" + section.title, anchor: .top)
                }
            }
        }
    }

    private func choice(_ name: String) -> some View {
        Button {
            selection = name
        } label: {
            ToileIconView(name: name, size: 28,
                          symbolColor: selection == name ? .white : .primary)
                .frame(width: 44, height: 44)
                // The chosen one sits on an accent circle, as in Reminders.
                .background {
                    if selection == name {
                        Circle().fill(ToileIcons.isDrawn(name)
                                      ? Color.accentColor.opacity(0.28) : Color.accentColor)
                    }
                }
                .overlay {
                    if selection == name && ToileIcons.isDrawn(name) {
                        Circle().strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(name)
        .help(ToileIcons.icon(named: name)?.title ?? name)
        .accessibilityLabel(ToileIcons.icon(named: name)?.title ?? name)
    }
}
