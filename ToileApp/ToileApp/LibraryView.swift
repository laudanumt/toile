import SwiftUI
import SwiftData
import Combine
import ToileCore
import LinkPresentation
#if os(iOS)
import PhotosUI
#endif

enum LibrarySection: String, Hashable, CaseIterable, Identifiable {
    // Declaration order is sidebar order: the Inbox first, as in Things, and the
    // Trash at the bottom.
    case inbox, handouts, videos, references, readLater, sewing, templates, trash

    var id: String { rawValue }
    var title: String {
        switch self {
        case .inbox: return "Inbox"
        case .handouts: return "Handouts"
        case .videos: return "Tutorials"
        case .references: return "References"
        case .readLater: return "Media"
        case .sewing: return "Sewing"
        case .templates: return "Templates"
        case .trash: return "Trash"
        }
    }
    var symbol: String {
        switch self {
        case .inbox: return "tray"
        case .handouts: return "doc.text"
        case .videos: return "play.rectangle"
        case .references: return "photo.on.rectangle.angled"
        case .readLater: return "bookmark"
        case .sewing: return "scissors"
        case .templates: return "square.on.square"
        case .trash: return "trash"
        }
    }
    /// The sidebar's filled icon, as in Things: one colour per section so each is
    /// found by colour before it is read.
    /// The section's part of its icon's name in Assets.xcassets: "section.<style>.<this>".
    var iconName: String {
        switch self {
        case .inbox: return "inbox"
        case .handouts: return "handouts"
        case .videos: return "tutorials"
        case .references: return "references"
        case .readLater: return "readlater"
        case .sewing: return "sewing"
        case .templates: return "templates"
        case .trash: return "trash"
        }
    }

    /// The section's drawn icon in Assets.xcassets.
    var iconAsset: String { "section.\(iconName)" }

    var sidebarSymbol: String {
        switch self {
        case .inbox: return "tray.fill"
        case .handouts: return "doc.text.fill"
        case .videos: return "play.rectangle.fill"
        case .references: return "photo.fill.on.rectangle.fill"
        case .readLater: return "bookmark.fill"
        case .sewing: return "scissors"
        case .templates: return "square.on.square.fill"
        case .trash: return "trash.fill"
        }
    }
    var tint: Color {
        switch self {
        case .inbox: return Color(red: 0.30, green: 0.61, blue: 0.94)
        case .handouts: return Color(red: 0.84, green: 0.25, blue: 0.25)
        case .videos: return Color(red: 0.25, green: 0.50, blue: 0.90)
        case .references: return Color(red: 0.55, green: 0.37, blue: 0.82)
        case .readLater: return Color(red: 0.87, green: 0.59, blue: 0.16)
        case .sewing: return Color(red: 0.91, green: 0.42, blue: 0.56)
        case .templates: return Color(red: 0.16, green: 0.62, blue: 0.55)
        case .trash: return Color(red: 0.55, green: 0.55, blue: 0.54)
        }
    }
}

/// How a list is ordered. The raw values are written into saved settings, so renaming
/// one would silently reset everybody's choice.
enum LibrarySort: String, CaseIterable, Identifiable {
    case name, dateCreated, dateModified

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "Name"
        case .dateCreated: return "Date created"
        case .dateModified: return "Date modified"
        }
    }

    /// The icon its menu row starts with.
    var symbol: String {
        switch self {
        case .name: return "textformat"
        case .dateCreated: return "calendar"
        case .dateModified: return "clock"
        }
    }

    /// Names read best A to Z, dates read best newest first.
    var defaultAscending: Bool { self == .name }
}

/// What the sidebar can be showing: one of the built-in lists, or a project.
enum SidebarItem: Hashable {
    case builtin(LibrarySection)
    case project(UUID)
}

struct LibraryView: View {
    let library: LibraryStore

    #if os(iOS)
    /// A full iPad window is `.regular`; an iPhone, and an iPad in Slide Over, are
    /// `.compact`. Bars follow it rather than the operating system, so a narrow
    /// iPad window behaves like a phone and a wide one like a Mac.
    @Environment(\.horizontalSizeClass) private var width
    private var isNarrow: Bool { width == .compact }
    #else
    private var isNarrow: Bool { false }
    #endif

    @Environment(\.modelContext) private var context
    @Query(sort: \Project.order) private var projects: [Project]
    @Query(filter: #Predicate<Handout> { $0.deletedAt == nil }) private var liveHandouts: [Handout]
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt == nil && $0.isDone == false })
    private var unreadItems: [ReadLaterItem]
    @Query(filter: #Predicate<BlockTemplate> { $0.deletedAt == nil }, sort: \BlockTemplate.name)
    private var liveTemplates: [BlockTemplate]
    @Query(filter: #Predicate<Asset> { $0.kindRaw == "video" }) private var videoAssets: [Asset]
    @Query(filter: #Predicate<ReferenceItem> { $0.deletedAt == nil }) private var liveReferences: [ReferenceItem]
    @Query(filter: #Predicate<SewingOrder> { $0.deletedAt == nil }) private var liveSewing: [SewingOrder]
    @Query(filter: #Predicate<SewingOrder> { $0.deletedAt != nil }) private var trashedSewing: [SewingOrder]
    @Query(filter: #Predicate<Handout> { $0.deletedAt != nil }) private var trashedHandouts: [Handout]
    @Query(filter: #Predicate<ReferenceItem> { $0.deletedAt != nil }) private var trashedReferences: [ReferenceItem]
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt != nil }) private var trashedReadLater: [ReadLaterItem]
    @Query(filter: #Predicate<BlockTemplate> { $0.deletedAt != nil }) private var trashedTemplates: [BlockTemplate]
    /// Shared from other apps and not yet filed.
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt == nil && $0.placeRaw == "inbox" },
           sort: \ReadLaterItem.addedAt, order: .reverse)
    private var inboxLinks: [ReadLaterItem]
    @Query(filter: #Predicate<Handout> { $0.deletedAt == nil && $0.inInbox == true },
           sort: \Handout.createdAt, order: .reverse)
    private var inboxHandouts: [Handout]
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt == nil && $0.placeRaw == "tutorials" })
    private var tutorialLinks: [ReadLaterItem]
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    #if os(iOS)
    // On iPhone the app opens on the list of sections, like Notes opens on Folders,
    // so nothing is chosen until you tap.
    @State private var selection: SidebarItem? = nil
    #else
    // Optional because that is what List requires on iOS.
    @State private var selection: SidebarItem? = .builtin(.handouts)
    #endif
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar
    @State private var projectsExpanded = true
    @State private var editingProject: Project?
    @State private var showingNewProject = false
    @State private var search = ""
    @State private var selectedHandout: Handout?
    @State private var selectedReference: ReferenceItem?
    @State private var selectedSewing: SewingOrder?
    /// A handout list is in Select mode (it reports this up), so the bottom bar is
    /// its Move and Trash, not search and +.
    @State private var listSelecting = false
    @State private var selectedTemplate: BlockTemplate?
    @State private var selectedBuiltIn: MeasurementTemplate?
    @State private var selectedPageTemplate: PageTemplate?
    @State private var showingImporter = false
    /// Set by the page's + → Files…: the chosen files go into the open handout
    /// rather than each becoming a handout of its own.
    @State private var importingIntoPage = false
    /// Goes up whenever the clipboard may have changed, so the + menu redraws and
    /// shows Paste only when there is something to paste.
    @State private var clipboardVersion = 0
    #if os(iOS)
    /// The page's + → Photo Library.
    @State private var choosingPagePhotos = false
    @State private var pagePhotos: [PhotosPickerItem] = []
    #endif
    @State private var showingAddLink = false
    /// Width of the list column, measured, so the title can fill it and leave the
    /// plus and sort capsule at the column's right edge. macOS ignores toolbar
    /// spacers inside a column's own slot, so the title does the pushing.
    @State private var listWidth: CGFloat = 220
    @AppStorage("librarySortField") private var sortField: LibrarySort = .dateModified
    @AppStorage("librarySortAscending") private var sortAscending = false
    @AppStorage(ListViewModes.storageKey) private var viewModes = ""
    /// Why iCloud is not syncing, if it is not. Read from a stored copy rather
    /// than straight off ToileApp, so the warning appears when sync fails rather
    /// than whenever the screen happens to be drawn again.
    @State private var syncProblem: String? = ToileApp.syncProblem

    var body: some View {
        splitView
            .task {
                collectShared()
                renameOldMeasurementTitles()
                syncProblem = ToileApp.syncProblem
                await fillMissingHeadlines()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { collectShared() }
            }
            // Sync can fail long after launch, so the warning listens rather than
            // waiting to be asked.
            .onReceive(NotificationCenter.default.publisher(for: .toileSyncChanged)) { _ in
                syncProblem = ToileApp.syncProblem
            }
            #if DEBUG
            .task {
                // `-uiDemo`: open the sample handout straight away.
                guard CommandLine.arguments.contains("-uiDemo"), selectedHandout == nil else { return }
                selection = .builtin(.handouts)
                try? await Task.sleep(for: .milliseconds(300))
                // `-uiDemoList`: stop at the list instead, to check how lists look.
                // Add `-uiDemoSection <name>` (e.g. sewing, trash) for another list.
                if CommandLine.arguments.contains("-uiDemoList") {
                    let args = CommandLine.arguments
                    if let i = args.firstIndex(of: "-uiDemoSection"), i + 1 < args.count,
                       let section = LibrarySection(rawValue: args[i + 1]) {
                        selection = .builtin(section)
                    }
                    compactColumn = .content
                    return
                }
                selectedHandout = try? context.fetch(FetchDescriptor<Handout>()).first
                compactColumn = .detail
            }
            #endif
    }

    private var splitView: some View {
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            Group {
                #if os(iOS)
                homeScreen
                #else
                sidebarList
                #endif
            }
            #if os(iOS)
            // Beside a page, the sidebar is its own surface and takes the warmer
            // tone. On a phone it is the whole screen, so it stays the page colour.
            .background(isNarrow ? DS.Palette.background : DS.Palette.sidebar)
            #endif
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            #if os(iOS)
            // The opening screen, laid out like Notes' Folders: large title, grouped
            // rounded sections, new-project and Edit at the top, search and a new
            // handout at the bottom. All standard parts, so spacing, Dynamic Type
            // and dark mode come from the system instead of being tuned by hand.
            .listStyle(.insetGrouped)
            // The name sits on the same line as Edit and +, at the left, rather than
            // as a large title below them: a compact bar, like Things.
            .navigationTitle("Toile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .searchable(text: $search, prompt: "Search or #tag")
            .toolbar {
                // Apple's place for a list's main action: + at the top right, beside
                // Edit. It holds everything you can start from here: a handout, blank
                // or from a template, and a project. The bottom bar is left to search.
                ToolbarItem(placement: .topBarLeading) {
                    // A wordmark: capitals with a little air between them, the way
                    // fashion labels set a name. VoiceOver still reads it as a word.
                    Text("TOILE")
                        // The wordmark alone is set in SF Pro Black, Apple's system
                        // face at its heaviest, apart from the Fira used for reading.
                        .font(.system(.title, design: .default, weight: .black))
                        .tracking(1.5)
                        .fixedSize()
                        .accessibilityLabel("Toile")
                        .accessibilityAddTraits(.isHeader)
                }
                // A name, not a button: no glass capsule behind it.
                .sharedBackgroundVisibility(.hidden)
                // No Edit: projects are reordered, renamed and deleted by touching
                // and holding one, which is all Edit was for. Nothing else sits up
                // here either, so + at the bottom is the home screen's only button.
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                AddButton(search: true, narrow: isNarrow) {
                    newHandoutItems(run: newHandoutFromHome)
                    Divider()
                    Button { showingNewProject = true } label: {
                        Label("New Project", systemImage: "folder.badge.plus")
                    }
                }
            }
            #else
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                if let problem = syncProblem {
                    Label("iCloud sync is off", systemImage: "exclamationmark.icloud")
                        .font(.toile(.caption))
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .help(problem)
                }
                Button { showingNewProject = true } label: {
                    Label("New project", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                }
            }
            #endif
        } content: {
            Group {
                if !search.isEmpty && selection != .builtin(.trash) {
                    searchResults
                } else {
                switch selection {
                case .builtin(.inbox):
                    InboxListView(search: search, selection: $selectedHandout,
                                  mode: viewMode, onOpen: openCard, library: library)
                case .builtin(.videos):
                    TutorialsListView(library: library, search: search, mode: viewMode)
                case .builtin(.references):
                    ReferenceGridView(library: library, search: search, projectID: nil,
                                      sort: sortField, ascending: sortAscending,
                                      selection: $selectedReference)
                case .builtin(.readLater):
                    ReadLaterListView(search: search, sort: sortField, ascending: sortAscending, place: .readLater,
                                      mode: viewMode)
                case .builtin(.templates):
                    TemplateListView(search: search, selection: $selectedTemplate, builtIn: $selectedBuiltIn,
                                     page: $selectedPageTemplate)
                case .builtin(.sewing):
                    SewingListView(search: search, selection: $selectedSewing)
                case .builtin(.trash):
                    TrashListView()
                case .project(let id):
                    HandoutListView(search: search, projectID: id, library: library,
                                    sort: sortField, ascending: sortAscending,
                                    selection: $selectedHandout, mode: viewMode,
                                    isSelecting: $listSelecting, onOpen: openCard)
                case .builtin(.handouts), nil:
                    HandoutListView(search: search, projectID: nil, library: library,
                                    sort: sortField, ascending: sortAscending,
                                    selection: $selectedHandout, mode: viewMode,
                                    isSelecting: $listSelecting, onOpen: openCard)
                }
                }
            }
            // The app background behind every list in the middle column, set once here
            // rather than in each list.
            .toileBackground()
            .background(GeometryReader { geo in
                Color.clear
                    .onAppear { listWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, width in listWidth = width }
            })
            #if os(macOS)
            // The title is drawn as a toolbar item instead, so the plus and the sort
            // menu can sit after it rather than being pushed in front of it.
            .navigationTitle("")
            #else
            .navigationTitle(currentTitle)
            // The sidebar draws its wordmark as a bar item, which sits in the bar
            // rather than below it. A large title here would start lower than the
            // wordmark and the two columns would read as misaligned, so on a wide
            // window this title sits in the bar as well and the headings line up.
            .navigationBarTitleDisplayMode(isNarrow ? .large : .inline)
            // An inline title centres itself, which would leave this heading adrift
            // over a left-aligned list while the wordmark sits hard left. On a wide
            // window it is drawn as a leading item instead, so both columns head
            // their content from the same edge.
            .toolbar(removing: isNarrow ? nil : .title)
            .toolbar {
                if !isNarrow {
                    ToolbarItem(placement: .topBarLeading) {
                        Text(currentTitle)
                            .font(.toile(.headline))
                            .lineLimit(1)
                            .fixedSize()
                            .accessibilityAddTraits(.isHeader)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            #endif
            #if os(macOS)
            // Escape closes what is open, which is also what brings sort back.
            .onExitCommand {
                selectedHandout = nil
                selectedReference = nil
                selectedTemplate = nil
                selectedBuiltIn = nil; selectedPageTemplate = nil
            }
            #endif
            // One search field, never two. On a phone each screen is alone, so the
            // list carries its own; on a wide iPad both columns are on screen at
            // once and the sidebar's field already searches the whole library, so
            // this column leaves it to that one.
            .searchableWhenNarrow(text: $search, narrow: isNarrow, prompt: "Search or #tag")
            // Clicking a tag on a handout fills the search with it.
            .onReceive(NotificationCenter.default.publisher(for: .toileSearchRequested)) { note in
                if let query = note.object as? String { search = query }
            }
            .toolbar {
                // Plus and sort sit with the list they act on; Import stays where it
                // was, out at the window's trailing edge.
                #if os(macOS)
                // The list column's own bar: its title lined up with the rows below,
                // and its buttons pinned against the divider. One item the width of
                // the column, so the buttons stay at the edge whether one or two are
                // showing (sort hides while a handout is open).
                ToolbarItem(placement: .navigation) {
                    HStack(spacing: 0) {
                        Text(currentTitle)
                            .font(.toile(.headline))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            // The rows' text starts 12 points in; the bar starts 3 in.
                            .padding(.leading, 9)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedHandout = nil
                                selectedReference = nil
                                selectedTemplate = nil
                                selectedBuiltIn = nil; selectedPageTemplate = nil
                            }
                        Spacer(minLength: DS.Space.s)
                        if listHasButtons {
                            HStack(spacing: 0) {
                                if selection != .builtin(.trash) && selection != .builtin(.templates) {
                                    newItemButton.frame(width: 30, height: 28)
                                }
                                if showsSortMenu { sortMenu.frame(width: 30, height: 28) }
                            }
                            .labelStyle(.iconOnly)
                            .menuStyle(.button)
                            .buttonStyle(.borderless)
                            .padding(.horizontal, 3)
                            .glassEffect(.regular.interactive(), in: Capsule())
                        }
                    }
                    .frame(width: max(listWidth - 11, 120))
                }
                // A label with its own capsule of buttons, not one big capsule.
                .sharedBackgroundVisibility(.hidden)
                #else
                // Top right on iPhone and iPad, as on the home screen and in Apple's
                // own apps: Back stays alone on the left.
                // Two separate buttons, each in its own circle, as in Apple's apps:
                // + makes something, the arrows change the order.
                // Sort (and View as) stay at the top right; + goes to the bottom
                // right, beside search, where a thumb reaches it.
                if showsSortMenu {
                    ToolbarItem(placement: .topBarTrailing) { sortMenu }
                }
                // While a list is selecting, its own Move and Trash bar takes the
                // bottom, as in Notes: no search and no + beside them.
                if !listSelecting {
                    if selection != .builtin(.trash) && selection != .builtin(.templates) {
                        AddButton(search: true, narrow: isNarrow) { newItemMenuItems }
                    } else if isNarrow {
                        DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    }
                }
                #endif
            }
        } detail: {
            Group {
            if selection == .builtin(.references) {
                if let selectedReference {
                    ReferenceDetailView(item: selectedReference, library: library)
                } else {
                    ContentUnavailableView("Nothing selected",
                                           systemImage: "photo.on.rectangle.angled",
                                           description: Text("Pick a reference to see it full size."))
                }
            } else if selection == .builtin(.sewing) {
                if let selectedSewing, selectedSewing.deletedAt == nil {
                    SewingOrderView(order: selectedSewing)
                } else {
                    ContentUnavailableView("Sewing", systemImage: "scissors",
                                           description: Text("Start a garment with +. Its steps come in sewing order; tick each one off as you go."))
                }
            } else if selection == .builtin(.templates), let selectedTemplate {
                TemplateDetailView(template: selectedTemplate)
            } else if selection == .builtin(.templates), let selectedBuiltIn {
                BuiltInTemplateView(template: selectedBuiltIn)
            } else if selection == .builtin(.templates), let selectedPageTemplate {
                PageTemplateView(template: selectedPageTemplate) {
                    let template = selectedPageTemplate
                    selection = .builtin(.handouts)
                    // After the section change has cleared what was open, not before.
                    Task { @MainActor in newHandout(from: template) }
                }
            } else if let selectedHandout, showsHandoutPages {
                HandoutDetailView(handout: selectedHandout, library: library)
            } else {
                emptyDetail
            }
            }
            // Fill the pane first, or the bar attaches under whatever is in the
            // middle of it rather than to the bottom of the window.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toileBackground()
            // Things-style bar along the bottom of the page: add a block, add a
            // heading, bring in a file. Not shown for References, which are pictures.
            #if os(macOS)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Only where handouts are: elsewhere a heading button has nothing to act on.
                if showsHandoutPages {
                    PageBottomBar(canEdit: selectedHandout != nil,
                                  templates: liveTemplates,
                                  onImport: importIntoPage)
                }
            }
            #else
            // iPhone and iPad: no bar along the bottom. Add sits at the top right as
            // the primary action, as in Notes and Reminders, with the handout's own
            // menu grouped just before it.
            .toolbar {
                if showsHandoutPages {
                    if selectedHandout != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu {
                                Button("Duplicate", systemImage: "plus.square.on.square") {
                                    NotificationCenter.default.post(name: .toileDuplicateRequested, object: nil)
                                }
                                Button("Export as PDF\u{2026}", systemImage: "square.and.arrow.up") {
                                    NotificationCenter.default.post(name: .toileExportRequested, object: nil)
                                }
                                Divider()
                                Button("Move to Trash", systemImage: "trash", role: .destructive) {
                                    NotificationCenter.default.post(name: .toileTrashRequested, object: nil)
                                }
                            } label: {
                                Label("More", systemImage: "ellipsis")
                            }
                        }
                    }
                    AddButton(search: false, narrow: isNarrow, label: "Add") {
                        AddBlockMenuItems(canEdit: selectedHandout != nil,
                                          templates: liveTemplates,
                                          onImport: importIntoPage,
                                          onPhotos: { choosingPagePhotos = true },
                                          clipboardVersion: clipboardVersion)
                    }
                }
            }
            #endif
        }
        // The Mac searches from the window toolbar, at the trailing edge, the way
        // Finder and Mail do. It drives the same search as the other platforms;
        // only where the field sits differs.
        #if os(macOS)
        .searchable(text: $search, placement: .toolbar, prompt: "Search or #tag")
        #endif
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.pdf, .image, .movie, .rtf, .plainText, .item],
                      allowsMultipleSelection: true) { result in
            let intoPage = importingIntoPage
            importingIntoPage = false
            guard case .success(let urls) = result else { return }
            if intoPage, let handout = selectedHandout {
                addFiles(urls, to: handout)
            } else {
                importFiles(urls)
            }
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            clipboardVersion += 1
        }
        // Copying in another app posts nothing here, so look again on return.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            clipboardVersion += 1
        }
        // Photos chosen from the page's + menu. As in AddPictureMenu, each is
        // written to a temporary file and goes through the same import as files,
        // so it lands in Originals and syncs like any other picture.
        .photosPicker(isPresented: $choosingPagePhotos, selection: $pagePhotos, matching: .images)
        .onChange(of: pagePhotos) { _, items in
            guard !items.isEmpty else { return }
            pagePhotos = []
            Task { @MainActor in
                var urls: [URL] = []
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let url = FileManager.default.temporaryDirectory
                        .appendingPathComponent("Photo-\(UUID().uuidString.prefix(8)).\(ext)")
                    if (try? data.write(to: url)) != nil { urls.append(url) }
                }
                if let handout = selectedHandout, !urls.isEmpty { addFiles(urls, to: handout) }
                for url in urls { try? FileManager.default.removeItem(at: url) }
            }
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .toileImportRequested)) { _ in
            showingImporter = true
        }
        .onChange(of: selection) { _, _ in
            // The detail pane belongs to the section you are in; leaving a handout
            // showing while you browse Tutorials is just confusing.
            selectedHandout = nil
            selectedReference = nil
            selectedSewing = nil
            listSelecting = false
            selectedTemplate = nil
                selectedBuiltIn = nil; selectedPageTemplate = nil
        }
        .sheet(isPresented: $showingNewProject) {
            ProjectSheet(project: nil) { name, symbol in
                let project = Project(name: name, symbol: symbol, order: projects.count)
                context.insert(project)
                selection = .project(project.id)
            }
        }
        .sheet(item: $editingProject) { project in
            ProjectSheet(project: project) { name, symbol in
                project.name = name
                project.symbol = symbol
            }
        }
        .sheet(isPresented: $showingAddLink) {
            AddLinkSheet { title, url, kind in
                let item = ReadLaterItem(title: title, urlString: url.absoluteString, kind: kind)
                // Saved where you are: the Inbox, Tutorials, or Media.
                switch selection {
                case .builtin(.inbox): item.file(in: .inbox)
                case .builtin(.videos): item.file(in: .tutorials)
                default: item.file(in: .readLater)
                }
                context.insert(item)
                Task { await Headlines.fill(item) }
            }
        }
    }

    /// Handouts and projects are the sections whose right-hand pane is a page.
    private var showsHandoutPages: Bool {
        switch selection {
        case .builtin(.handouts), .builtin(.inbox), .project: return true
        default: return false
        }
    }

    /// What the right-hand pane says when there is nothing open, in words that fit
    /// the section you are in rather than always talking about handouts.
    @ViewBuilder
    private var emptyDetail: some View {
        switch selection {
        case .builtin(.inbox):
            ContentUnavailableView("Inbox", systemImage: "tray",
                                   description: Text("Things shared to Toile from other apps land here. Drag them onto a section or a project to file them."))
        case .builtin(.videos):
            ContentUnavailableView("Tutorials", systemImage: "play.rectangle",
                                   description: Text("Save a video link with +, share one from YouTube, or import video files with File ▸ Import Files… (⇧⌘I)."))
        case .builtin(.readLater):
            ContentUnavailableView("Media", systemImage: "bookmark",
                                   description: Text("Press play on a video to watch it in the list, or open a link in your browser."))
        case .builtin(.templates):
            ContentUnavailableView("Templates", systemImage: "square.on.square",
                                   description: Text("Save any block as a template from its ⋯ menu. Add it to a handout with + in the bottom bar."))
        case .builtin(.sewing):
            ContentUnavailableView("Sewing", systemImage: "scissors",
                                   description: Text("Start a garment with +, then tick off each step as you sew."))
        case .builtin(.trash):
            ContentUnavailableView("Trash", systemImage: "trash",
                                   description: Text("Right-click something to put it back or delete it for good."))
        default:
            ContentUnavailableView("Nothing selected", systemImage: "doc.text",
                                   description: Text("Pick a handout, or make a new one with +."))
        }
    }

    /// The sections at the top of the list. On iPhone, Trash gets a group of its own
    /// at the bottom, the way Notes keeps Recently Deleted apart.
    private var mainSections: [LibrarySection] {
        #if os(iOS)
        LibrarySection.allCases.filter { $0 != .trash && $0 != .inbox }
        #else
        LibrarySection.allCases
        #endif
    }

    @ViewBuilder
    private func sectionIcon(_ item: LibrarySection) -> some View {
        // Drawn in full colour, like the section icons in Things.
        #if os(iOS)
        // 32 pt, as large as Things draws its list icons.
        Image(item.iconAsset).resizable().scaledToFit().frame(width: 32, height: 32).frame(width: 36)
        #else
        Image(item.iconAsset).resizable().scaledToFit().frame(width: 20, height: 20).frame(width: 22, height: 22)
        #endif
    }

    @ViewBuilder
    private func projectIcon(_ project: Project) -> some View {
        #if os(iOS)
        ToileIconView(name: project.symbol, size: 22).frame(width: 30)
        #else
        // A project's own icon on a soft grey tile, so projects read as a different
        // kind of thing from the coloured sections above.
        ToileIconView(name: project.symbol, size: 15, symbolColor: .secondary)
            .frame(width: 22, height: 22)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        #endif
    }

    private func moveProjects(from source: IndexSet, to destination: Int) {
        var ordered = projects
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, project) in ordered.enumerated() { project.order = index }
    }

    private func deleteProjects(at offsets: IndexSet) {
        for index in offsets {
            let project = projects[index]
            // Handouts survive; they just stop being filed here.
            if selection == .project(project.id) { selection = nil }
            context.delete(project)
        }
    }

    /// The choices for a new handout, the same wherever you start one: the Mac's +
    /// and the phone's pencil. `run` decides what happens around making it.
    @ViewBuilder
    private func newHandoutItems(run: @escaping (@escaping () -> Void) -> Void) -> some View {
        Button { run { newHandout() } } label: { Label("Text Document", systemImage: "doc.text") }
        // A fitting is made often enough, and differs enough from a document, to sit
        // at the top rather than among the templates. In a project it joins that project.
        Button { run { newHandout(from: PageTemplates.fitting) } } label: {
            Label("Fitting", systemImage: PageTemplates.fitting.symbol)
        }
        Button { run { newHandout(from: PageTemplates.collection) } } label: {
            Label("Collection Plan", systemImage: PageTemplates.collection.symbol)
        }
        Divider()
        Section("From a template") {
            ForEach(PageTemplates.all.filter { $0.id != PageTemplates.fitting.id && $0.id != PageTemplates.collection.id }) { template in
                Button(template.name, systemImage: template.symbol) { run { newHandout(from: template) } }
            }
            ForEach(MeasurementTemplates.builtIns) { template in
                Button(template.name, systemImage: "doc.richtext") { run { newHandout(from: template) } }
            }
            // Your own templates belong here too: one list of templates,
            // wherever you start from.
            ForEach(liveTemplates, id: \.id) { template in
                Button(template.name, systemImage: "doc.richtext") { run { newHandout(from: template) } }
            }
        }
    }

    /// From the home screen a new handout opens straight away, as in Notes: go to
    /// Handouts first, then make it, then show it.
    private func newHandoutFromHome(_ make: @escaping () -> Void) {
        selection = .builtin(.handouts)
        // After the section change has cleared what was open, not before.
        Task { @MainActor in
            make()
            compactColumn = .detail
        }
    }

    /// The Mac's sidebar.
    private var sidebarList: some View {
    List(selection: $selection) {
        #if os(iOS)
        // What you shared from other apps sits on the home screen itself,
        // ready to be dragged onto a section below.
        if !inboxLinks.isEmpty || !inboxHandouts.isEmpty {
            Section {
                ForEach(inboxLinks, id: \.id) { item in InboxHomeRow(link: item) }
                ForEach(inboxHandouts, id: \.id) { handout in
                    InboxHomeRow(handout: handout) { openFromHome(handout) }
                }
            } header: {
                Text("Inbox")
            } footer: {
                Text("Drag onto a section, or touch and hold to file.")
            }
        }
        #endif
        Section {
            ForEach(mainSections) { item in
                sidebarRow(item.title, count: count(for: item)) { sectionIcon(item) }
                    .tag(SidebarItem.builtin(item))
                    // Drop a link or a shared PDF here to file it.
                    .dropDestination(for: String.self) { payloads, _ in
                        file(payloads, into: .builtin(item))
                    }
            }
        }

        if !projects.isEmpty {
            // Folds away like the account groups in Notes.
            Section(isExpanded: $projectsExpanded) {
                ForEach(projects, id: \.id) { project in
                    // A project's own icon on a soft grey tile, so projects
                    // read as a different kind of thing from the coloured
                    // sections above.
                    sidebarRow(project.name, count: project.handoutCount) {
                        projectIcon(project)
                    }
                    .tag(SidebarItem.project(project.id))
                    .dropDestination(for: String.self) { payloads, _ in
                        file(payloads, into: .project(project.id))
                    }
                    .contextMenu {
                        Button("Rename\u{2026}", systemImage: "pencil") { editingProject = project }
                        Button("Delete project", systemImage: "trash", role: .destructive) {
                            // Handouts survive; they just stop being filed here.
                            context.delete(project)
                            if selection == .project(project.id) {
                                selection = .builtin(.handouts)
                            }
                        }
                    }
                }
                // Edit on iPhone, drag on the Mac: reorder, or swipe to delete.
                .onMove(perform: moveProjects)
                .onDelete(perform: deleteProjects)
            } header: {
                Text("Projects").textCase(.uppercase)
            }
        }

        #if os(iOS)
        // Only a sync warning is left here.
        if syncProblem != nil {
            Section {
            } footer: {
                Label("iCloud sync is off", systemImage: "exclamationmark.icloud")
                    .foregroundStyle(Color.orange)
            }
        }
        #endif
    }
    }

    #if os(iOS)
    // MARK: iPhone and iPad home screen

    /// The home screen, drawn as grouped cards on a scrolling page rather than as a
    /// List: an iOS List takes every drop itself, so a link could never be dropped
    /// on one of its rows. Here each section row is its own drop target and lights
    /// up while something is dragged over it.
    @ViewBuilder private var homeScreen: some View {
        if search.isEmpty {
            homeSections
        } else {
            searchResults
        }
    }

    private var homeSections: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !inboxLinks.isEmpty || !inboxHandouts.isEmpty {
                    homeGroup(header: "Inbox", footer: "Drag onto a section, or touch and hold to file.") {
                        ForEach(Array(inboxLinks.enumerated()), id: \.element.id) { index, item in
                            InboxHomeRow(link: item).homeRowPadding()
                        }
                        ForEach(Array(inboxHandouts.enumerated()), id: \.element.id) { index, handout in
                            InboxHomeRow(handout: handout) { openFromHome(handout) }.homeRowPadding()
                        }
                    }
                }
                homeGroup {
                    ForEach(Array(mainSections.enumerated()), id: \.element) { index, item in
                        HomeDropRow(isSelected: selection == .builtin(item),
                                    onTap: { open(.builtin(item)) },
                                    onDrop: { file($0, into: .builtin(item)) }) {
                            sidebarRow(item.title, count: count(for: item)) { sectionIcon(item) }
                        }
                    }
                }
                // One line after Templates, as Things draws one between its groups,
                // so the built-in sections read apart from the projects below.
                Divider().padding(.horizontal, 20)
                if !projects.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation { projectsExpanded.toggle() }
                        } label: {
                            HStack {
                                // Set like the TOILE wordmark above it, in SF Pro
                                // Black, but at the size it already had, so it reads
                                // as the same hand without shouting over the name.
                                Text("Projects")
                                    .textCase(.uppercase)
                                    .font(.system(.title3, design: .default, weight: .black))
                                    .tracking(1)
                                    .foregroundStyle(Color.primary)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .rotationEffect(.degrees(projectsExpanded ? 0 : -90))
                                    .foregroundStyle(Color.secondary)
                            }
                            .padding(.horizontal, 20)
                        }
                        .buttonStyle(.plain)
                        if projectsExpanded {
                            homeGroup {
                                ForEach(Array(projects.enumerated()), id: \.element.id) { index, project in
                                            HomeDropRow(isSelected: selection == .project(project.id),
                                                onTap: { open(.project(project.id)) },
                                                onDrop: { file($0, into: .project(project.id)) }) {
                                        sidebarRow(project.name, count: project.handoutCount) { projectIcon(project) }
                                    }
                                    .contextMenu {
                                        Button("Rename\u{2026}", systemImage: "pencil") { editingProject = project }
                                        Button("Move Up", systemImage: "arrow.up") { nudge(project, by: -1) }.disabled(index == 0)
                                        Button("Move Down", systemImage: "arrow.down") { nudge(project, by: 1) }.disabled(index == projects.count - 1)
                                        Divider()
                                        Button("Delete Project", systemImage: "trash", role: .destructive) {
                                            if selection == .project(project.id) { selection = nil }
                                            context.delete(project)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                homeGroup {
                    HomeDropRow(isSelected: selection == .builtin(.trash),
                                onTap: { open(.builtin(.trash)) },
                                onDrop: { file($0, into: .builtin(.trash)) }) {
                        sidebarRow(LibrarySection.trash.title, count: count(for: .trash)) { sectionIcon(.trash) }
                    }
                }
                if syncProblem != nil {
                    Label("iCloud sync is off", systemImage: "exclamationmark.icloud")
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 20)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func open(_ item: SidebarItem) {
        selection = item
        compactColumn = .content
    }

    private func nudge(_ project: Project, by step: Int) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        moveProjects(from: IndexSet(integer: index), to: step > 0 ? index + 2 : index - 1)
    }

    /// A rounded card of rows, with an optional caption above and below, matching
    /// Apple's grouped lists.
    private func homeGroup<Content: View>(header: String? = nil, footer: String? = nil,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                Text(header).font(.toile(.footnote)).foregroundStyle(Color.secondary).padding(.horizontal, 20)
            }
            // Rows sit straight on the page colour: no card behind them and no lines
            // between them, so the icons and names carry the list on their own. The
            // rows' own inset lines their icons up with TOILE and PROJECTS above.
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            if let footer {
                Text(footer).font(.toile(.footnote)).foregroundStyle(Color.secondary).padding(.horizontal, 20)
            }
        }
    }
    #endif

    // MARK: Inbox and filing

    /// Files what was dropped on a section or project. Each payload is
    /// "link:<id>" or "handout:<id>". Returns whether anything moved.
    private func file(_ payloads: [String], into target: SidebarItem) -> Bool {
        var moved = false
        for payload in payloads {
            let parts = payload.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { continue }
            if parts[0] == "link",
               let item = try? context.fetch(FetchDescriptor<ReadLaterItem>(predicate: #Predicate { $0.id == id })).first {
                switch target {
                case .builtin(.inbox): item.file(in: .inbox); moved = true
                case .builtin(.readLater): item.file(in: .readLater); moved = true
                case .builtin(.videos): item.file(in: .tutorials); moved = true
                case .builtin(.trash): item.moveToTrash(); moved = true
                default: break
                }
            } else if parts[0] == "handout",
                      let handout = try? context.fetch(FetchDescriptor<Handout>(predicate: #Predicate { $0.id == id })).first {
                switch target {
                case .builtin(.inbox): handout.inInbox = true; moved = true
                case .builtin(.handouts): handout.inInbox = false; moved = true
                case .project(let projectID):
                    handout.project = projects.first { $0.id == projectID }
                    handout.inInbox = false
                    moved = true
                case .builtin(.trash): handout.moveToTrash(); moved = true
                default: break
                }
            }
        }
        return moved
    }

    /// Takes in whatever was shared to Toile from other apps since it was last open.
    /// The two model-measurement templates were renamed "Measurements Female" and
    /// "Measurements Male". Handouts already made from them took the old title with
    /// them, so those are renamed once too, including the short-lived dotted form
    /// some devices already wrote; a title the user changed is left.
    private func renameOldMeasurementTitles() {
        let renames = ["Model measurements (womenswear)": "Measurements Female",
                       "Model measurements (menswear)": "Measurements Male",
                       "Measurements \u{00B7} Female": "Measurements Female",
                       "Measurements \u{00B7} Male": "Measurements Male"]
        guard let all = try? context.fetch(FetchDescriptor<Handout>()) else { return }
        for handout in all {
            if let new = renames[handout.title] { handout.title = new }
        }
    }

    private func collectShared() {
        guard let folder = SharedInbox.folder() else { return }
        for (entry, file) in SharedInbox.pending(in: folder) {
            switch entry.kind {
            case .link:
                if let raw = entry.url, let url = URL(string: raw) {
                    let item = ReadLaterItem(title: entry.title ?? LinkDetection.suggestedTitle(for: url),
                                             urlString: raw,
                                             kind: LinkDetection.looksLikeVideo(url) ? .video : .article)
                    item.file(in: .inbox)
                    context.insert(item)
                    Task { await Headlines.fill(item) }
                }
            case .file:
                if let file { importFiles([file], toInbox: true) }
            }
            SharedInbox.remove(entry, in: folder)
        }
    }

    /// Links saved with a stand-in title get the page's own headline.
    private func fillMissingHeadlines() async {
        for item in unreadItems where item.needsHeadline {
            await Headlines.fill(item)
        }
    }

    /// Opening a shared PDF from the home screen.
    /// One search for the whole library, wherever it is typed.
    private var searchResults: some View {
        SearchEverywhereView(search: search,
                             openHandout: { openResult($0) },
                             openReference: { item in
                                 selection = .builtin(.references)
                                 Task { @MainActor in
                                     selectedReference = item
                                     compactColumn = .detail
                                 }
                             },
                             openTemplate: { template in
                                 selection = .builtin(.templates)
                                 Task { @MainActor in
                                     selectedTemplate = template
                                     compactColumn = .detail
                                 }
                             },
                             openSewing: { garment in
                                 selection = .builtin(.sewing)
                                 Task { @MainActor in
                                     selectedSewing = garment
                                     compactColumn = .detail
                                 }
                             })
    }

    /// Opens a handout found by search in the section it lives in, so the page
    /// shows with the right bar around it. The search stays, so Back returns to
    /// the results.
    private func openResult(_ handout: Handout) {
        let home: SidebarItem
        if handout.inInbox { home = .builtin(.inbox) }
        else if let project = handout.project { home = .project(project.id) }
        else { home = .builtin(.handouts) }
        selection = home
        Task { @MainActor in
            selectedHandout = handout
            compactColumn = .detail
        }
    }

    private func openFromHome(_ handout: Handout) {
        selection = .builtin(.handouts)
        Task { @MainActor in
            selectedHandout = handout
            compactColumn = .detail
        }
    }

    /// One sidebar row: icon, name, and a count on the right when there is one.
    private func sidebarRow<Icon: View>(_ title: String, count: Int?,
                                        @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 10) {
            icon()
            #if os(iOS)
            Text(title).lineLimit(1).font(DS.homeRowTitle)
            #else
            Text(title).lineLimit(1)
            #endif
            Spacer(minLength: 4)
            #if os(iOS)
            // Every row shows its count on a phone, as in Notes, zero included.
            if let count {
                Text("\(count)")
                    .font(DS.homeRowCount)
                    .foregroundStyle(Color.secondary)
                    .monospacedDigit()
            }
            // The disclosure arrow Apple uses for a row that opens another screen.
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(uiColor: .tertiaryLabel))
                .padding(.leading, 6)
            #else
            if let count, count > 0 {
                Text("\(count)")
                    .font(.toile(.footnote))
                    .foregroundStyle(Color.secondary)
                    .monospacedDigit()
            }
            #endif
        }
    }

    /// Counts only where they mean something: how many handouts you have, and how
    /// much is still waiting to be read or watched.
    private func count(for section: LibrarySection) -> Int? {
        switch section {
        case .inbox: return inboxLinks.count + inboxHandouts.count
        case .handouts: return liveHandouts.count
        case .readLater: return unreadItems.filter { $0.place == .readLater }.count
        case .templates:
            return liveTemplates.count + MeasurementTemplates.builtIns.count + PageTemplates.all.count
        case .videos: return videoAssets.count + tutorialLinks.count
        case .references: return liveReferences.count
        case .sewing:
            // What is still on the table: garments started and not finished.
            return liveSewing.filter { !$0.isTemplate && $0.finishedAt == nil }.count
        case .trash:
            return trashedHandouts.count + trashedReferences.count
                + trashedReadLater.count + trashedTemplates.count + trashedSewing.count
        }
    }

    /// A plus makes something new. Which thing depends on the section you are in.
    private var newItemButton: some View {
        // Every + opens a short menu, and a blank text document is always the first
        // choice, whichever section you are in.
        Menu {
            newItemMenuItems
        } label: {
            Label("New", systemImage: "plus")
        }
        // One button, no disclosure arrow beside it; tapping the plus opens the list.
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Make something new")
    }

    /// What + offers in the section you are in, shared by the Mac's toolbar button
    /// and the iPhone and iPad bottom-right button.
    @ViewBuilder
    private var newItemMenuItems: some View {
            if selection == .builtin(.references) {
                textDocumentItem
                Button("Add References\u{2026}", systemImage: "photo.on.rectangle") { showingImporter = true }
            } else if selection == .builtin(.videos) {
                textDocumentItem
                Button("Add Video Link\u{2026}", systemImage: "link.badge.plus") { showingAddLink = true }
                Button("Import Video Files\u{2026}", systemImage: "film") { showingImporter = true }
            } else if selection == .builtin(.sewing) {
                // No text document here: what you make in Sewing is an order of your
                // own, written step by step, to start garments from.
                Button("New Sewing Order", systemImage: "square.and.pencil") {
                    let order = SewingOrder(name: "New sewing order", garment: "", symbol: "scissors",
                                            steps: [SewingStep("")], isTemplate: true)
                    context.insert(order)
                    selectedSewing = order
                    compactColumn = .detail
                }
                Divider()
                SewingStartItems(mine: liveSewing.filter(\.isTemplate).sorted { $0.name < $1.name }) { garment in
                    context.insert(garment)
                    selectedSewing = garment
                    compactColumn = .detail
                }
            } else if selection == .builtin(.readLater) || selection == .builtin(.inbox) {
                textDocumentItem
                Button("Add Link\u{2026}", systemImage: "link.badge.plus") { showingAddLink = true }
            } else {
                newHandoutItems { $0() }
            }
    }

    /// A new, empty text document, opened straight away. Made in Handouts, so from
    /// another section it takes you there.
    private var textDocumentItem: some View {
        Button { newHandoutFromHome { newHandout() } } label: {
            Label("Text Document", systemImage: "doc.text")
        }
    }

    private var listHasButtons: Bool {
        (selection != .builtin(.trash) && selection != .builtin(.templates)) || showsSortMenu
    }

    /// Picking several at once is only for the handout lists, and only as a list:
    /// a gallery has no ticks.
    private var canSelectHandouts: Bool {
        guard viewMode == .list else { return false }
        switch selection {
        case .builtin(.handouts), .project, nil: return true
        default: return false
        }
    }

    /// Tutorials come from the files themselves, and the Trash is always newest first,
    /// so neither of them has anything to sort.
    private var showsSortMenu: Bool {
        // With something open, the toolbar belongs to what is open. Sorting is for
        // when you are looking at the list, which is when nothing is selected.
        guard selectedHandout == nil, selectedReference == nil, selectedTemplate == nil,
              selectedSewing == nil,
              selectedBuiltIn == nil, selectedPageTemplate == nil else { return false }
        switch selection {
        case .builtin(.trash), .builtin(.templates), .builtin(.sewing): return false
        default: return true
        }
    }

    /// Where the List or Gallery choice is remembered: each section and project
    /// keeps its own. Only lists of handouts and links can be shown as a gallery.
    private var viewModeKey: String? {
        switch selection {
        case .builtin(.handouts), nil: return "handouts"
        case .builtin(.inbox): return "inbox"
        case .builtin(.readLater): return "readLater"
        case .builtin(.videos): return "tutorials"
        case .project(let id): return "project.\(id.uuidString)"
        default: return nil
        }
    }

    private var viewMode: ListViewMode {
        viewModeKey.map { ListViewModes.mode(for: $0, in: viewModes) } ?? .list
    }

    /// A card was tapped: on an iPhone the page has to be pushed into view, which a
    /// list row does by itself.
    private func openCard(_ handout: Handout) {
        compactColumn = .detail
    }

    private var sortMenu: some View {
        Menu {
            // Picking several at once starts here rather than from a button of its
            // own: it belongs with how the list is shown, not beside the title.
            if canSelectHandouts {
                Button {
                    withAnimation { listSelecting.toggle() }
                } label: {
                    Label(listSelecting ? "Done" : "Select", systemImage: "checkmark.circle")
                }
                Divider()
            }
            // As in Notes and Files: how the list looks first, then its order.
            if let key = viewModeKey {
                Section("View as") {
                    ForEach(ListViewMode.allCases) { mode in
                        Button {
                            viewModes = ListViewModes.setting(mode, for: key, in: viewModes)
                        } label: { checked(mode.title, icon: mode.symbol, on: mode == viewMode) }
                    }
                }
                Divider()
            }
            // Tutorials keep the files' own order, so they offer View as alone.
            if selection != .builtin(.videos) {
                ForEach(LibrarySort.allCases) { option in
                    Button { choose(option) } label: { checked(option.title, icon: option.symbol, on: option == sortField) }
                }
                Divider()
                Button { sortAscending = true } label: { checked("Ascending", icon: "arrow.up", on: sortAscending) }
                Button { sortAscending = false } label: { checked("Descending", icon: "arrow.down", on: !sortAscending) }
            }
        } label: {
            // Apple's sort symbol, so it is not mistaken for a menu of everything.
            Label("Sort", systemImage: "line.3.horizontal.decrease.circle")
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Choose how this list is ordered")
    }

    /// A menu row that starts with its own icon, or with a tick when it is the one
    /// in force.
    private func checked(_ title: String, icon: String, on: Bool) -> some View {
        Label(title, systemImage: on ? "checkmark" : icon)
    }

    /// Changing field takes that field's natural direction with it, but choosing the
    /// same field again leaves a direction you set by hand alone.
    private func choose(_ option: LibrarySort) {
        guard option != sortField else { return }
        sortField = option
        sortAscending = option.defaultAscending
    }

    private var currentProject: Project? {
        guard case .project(let id) = selection else { return nil }
        return projects.first { $0.id == id }
    }

    private var currentTitle: String {
        switch selection {
        case .builtin(let section): return section.title
        case .project(let id): return projects.first { $0.id == id }?.name ?? "Project"
        case nil: return LibrarySection.handouts.title
        }
    }

    private func newHandout() {
        let handout = Handout(title: "Untitled handout", origin: .created)
        // A handout made while a project is open belongs to that project.
        handout.project = currentProject
        // The title is already at the top of the page; repeating it as a heading
        // only made a second "Untitled handout". Start with a line to type on.
        let first = Block(kind: .text, order: 0)
        first.handout = handout
        context.insert(handout)
        context.insert(first)
        handout.reindex()
        selectedHandout = handout
    }

    /// A handout starting with one of your saved templates.
    private func newHandout(from template: BlockTemplate) {
        let handout = Handout(title: template.name, origin: .created)
        handout.project = currentProject
        context.insert(handout)
        let block = template.makeBlock(order: 0)
        block.handout = handout
        context.insert(block)
        handout.reindex()
        selectedHandout = handout
    }

    /// A handout with every block of a page template, ready to fill in.
    private func newHandout(from template: PageTemplate) {
        let handout = Handout(title: template.newTitle(), origin: .created)
        handout.project = currentProject
        context.insert(handout)
        for block in template.makeBlocks() {
            block.handout = handout
            context.insert(block)
        }
        handout.reindex()
        selectedHandout = handout
    }

    /// A handout built from a measurement template, ready to fill in.
    private func newHandout(from template: MeasurementTemplate) {
        let handout = Handout(title: template.name, origin: .created)
        handout.project = currentProject
        context.insert(handout)

        // No heading repeating the template's name: it is already the title.
        let sheet = Block(kind: .measurements, order: 0)
        sheet.sheet = template.sheet
        // A model's measurements are reference data for the whole project, so they are
        // shared by default — that is the only reason to keep them in a project at all.
        // The gear menu on the block turns it off.
        if template.id.hasSuffix("-model"), let project = currentProject {
            sheet.sharedName = project.name
        }
        sheet.handout = handout
        context.insert(sheet)

        handout.reindex()
        selectedHandout = handout
    }

    /// + → Files… on a handout page. With a handout open the files go into it;
    /// with none open each becomes a handout, as an import always has.
    private func importIntoPage() {
        importingIntoPage = true
        showingImporter = true
    }

    /// Files added from the page's + menu, at the end of the open handout, each as
    /// the block its kind calls for: a picture as an image, a video as a video, and
    /// anything else (a PDF, a Word file) as an attachment card.
    private func addFiles(_ urls: [URL], to handout: Handout) {
        var order = (handout.orderedBlocks.last?.order ?? -1) + 1
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let imported = try library.importFile(at: url)
                let asset = Asset(relativePath: imported.relativePath,
                                  originalFilename: imported.originalFilename,
                                  kind: imported.kind,
                                  contentType: imported.contentType,
                                  byteSize: imported.byteSize)
                context.insert(asset)
                let kind: BlockKind
                switch imported.kind {
                case .image: kind = .image
                case .video: kind = .video
                default: kind = .attachment
                }
                let block = Block(kind: kind, order: order)
                block.assetID = asset.id
                block.handout = handout
                context.insert(block)
                order += 1
            } catch {
                print("adding \(url.lastPathComponent) failed: \(error)")
            }
        }
        handout.reindex()
    }

    private func importFiles(_ urls: [URL], toInbox: Bool = false) {
        for url in urls {
            // A file chosen in an open panel is sandbox-scoped; the scope has to be
            // claimed before it can be read.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let imported = try library.importFile(at: url)
                let asset = Asset(relativePath: imported.relativePath,
                                  originalFilename: imported.originalFilename,
                                  kind: imported.kind,
                                  contentType: imported.contentType,
                                  byteSize: imported.byteSize)
                context.insert(asset)

                // Every imported file also becomes a handout, so it is searchable and
                // can have notes and measurements added beside it.
                let title = (imported.originalFilename as NSString).deletingPathExtension
                let handout = Handout(title: title, origin: .imported)
                handout.sourceAssetID = asset.id
                handout.project = toInbox ? nil : currentProject
                handout.inInbox = toInbox
                context.insert(handout)

                if !toInbox, selection == .builtin(.references), imported.kind == .image {
                    let item = ReferenceItem(title: (imported.originalFilename as NSString)
                        .deletingPathExtension, assetID: asset.id)
                    item.project = currentProject
                    context.insert(item)
                    continue
                }

                if imported.kind == .word {
                    // A Word file becomes editable blocks, while the .docx itself stays
                    // untouched in Originals and linked as the source.
                    buildBlocks(from: imported, asset: asset, into: handout)
                } else {
                    let block = Block(kind: imported.kind == .video ? .video : .attachment, order: 0)
                    block.assetID = asset.id
                    block.handout = handout
                    context.insert(block)
                }
                handout.reindex()
            } catch {
                print("import failed for \(url.lastPathComponent): \(error)")
            }
        }
    }

    /// Turns an imported Word file into blocks. If the conversion fails the file is
    /// still kept and shown as an attachment, so nothing is ever lost to a bad parse.
    private func buildBlocks(from imported: LibraryStore.ImportedFile,
                             asset: Asset,
                             into handout: Handout) {
        let source = library.url(forRelativePath: imported.relativePath)
        let pieces: [ImportedBlock]
        do {
            pieces = try WordImporter.read(contentsOf: source)
        } catch {
            let fallback = Block(kind: .attachment, order: 0)
            fallback.assetID = asset.id
            fallback.handout = handout
            fallback.caption = "Could not read this Word file as text: \(error.localizedDescription)"
            context.insert(fallback)
            return
        }

        var order = 0
        for piece in pieces {
            let block: Block
            switch piece {
            case .heading(let text, _):
                block = Block(kind: .heading, order: order)
                block.text = text
            case .paragraph(let text):
                block = Block(kind: .text, order: order)
                block.text = text
            case .listItem(let text):
                block = Block(kind: .text, order: order)
                block.text = "\u{2022} " + text
            case .image(let data):
                // Images pulled out of the document are derived files, so they go in
                // Media, never in Originals.
                let name = "Media/\(UUID().uuidString).png"
                guard let url = try? library.write(data, toRelativePath: name) else { continue }
                let imageAsset = Asset(relativePath: name,
                                       originalFilename: url.lastPathComponent,
                                       kind: .image,
                                       byteSize: data.count)
                context.insert(imageAsset)
                block = Block(kind: .image, order: order)
                block.assetID = imageAsset.id
            }
            block.handout = handout
            context.insert(block)
            order += 1
        }

        // The .docx itself stays available at the end of the handout.
        let original = Block(kind: .attachment, order: order)
        original.assetID = asset.id
        original.caption = "Original Word file, unchanged"
        original.handout = handout
        context.insert(original)
    }
}

struct HandoutListView: View {
    @State private var renaming: RenameRequest?
    let search: String
    /// nil means every handout; otherwise only those filed under this project.
    let projectID: UUID?
    let library: LibraryStore
    @Binding var selection: Handout?
    var mode: ListViewMode = .list
    var onOpen: (Handout) -> Void = { _ in }
    @Environment(\.modelContext) private var context
    @State private var exportResult: String? = nil
    @State private var pdfToSave: PDFFile?
    @Query private var handouts: [Handout]
    @Query(sort: \Project.order) private var projects: [Project]
    /// The handouts waiting for a new project made from "New Project…".
    @State private var movingToNewProject: [Handout] = []
    /// iPhone and iPad: Select turns on ticks, and a bar at the bottom moves the
    /// ticked handouts together. Select itself is in the screen's sort menu, which
    /// is above this view, so the state is held there and passed in.
    @Binding var isSelecting: Bool
    @State private var picked: Set<UUID> = []

    init(search: String, projectID: UUID?, library: LibraryStore,
         sort: LibrarySort, ascending: Bool, selection: Binding<Handout?>,
         mode: ListViewMode = .list, isSelecting: Binding<Bool> = .constant(false),
         onOpen: @escaping (Handout) -> Void = { _ in }) {
        self.search = search
        self.projectID = projectID
        self.library = library
        self._selection = selection
        self._isSelecting = isSelecting
        self.mode = mode
        self.onOpen = onOpen
        let order: SortOrder = ascending ? .forward : .reverse
        let sortBy: [SortDescriptor<Handout>]
        switch sort {
        case .name: sortBy = [SortDescriptor(\.title, order: order)]
        case .dateCreated: sortBy = [SortDescriptor(\.createdAt, order: order)]
        case .dateModified: sortBy = [SortDescriptor(\.updatedAt, order: order)]
        }
        // Trashed handouts are out of the list and out of search both, which is the
        // whole point: searching must not turn up something you deleted.
        let descriptor = FetchDescriptor<Handout>(
            predicate: #Predicate<Handout> { $0.deletedAt == nil },
            sortBy: sortBy)
        _handouts = Query(descriptor)
    }

    private var filtered: [Handout] {
        var items = handouts
        if let projectID {
            items = items.filter { $0.project?.id == projectID }
        }
        guard !search.isEmpty else { return items }
        // "#draping" means that tag, not every handout that mentions draping.
        if let tag = Tags.tagQuery(search) { return items.filter { $0.tags.contains(tag) } }
        let needle = search.lowercased()
        return items.filter { $0.searchIndex.lowercased().contains(needle) }
    }

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        Group {
            if mode == .gallery {
                HandoutGallery(handouts: filtered, library: library, selectedID: selection?.id,
                               onOpen: { handout in
                                   selection = handout
                                   onOpen(handout)
                               },
                               menu: { menu(for: $0) })
            } else if isSelecting {
                List(filtered, id: \.id, selection: $picked) { handout in
                    ListRow(handout.title.isEmpty ? "Untitled" : handout.title,
                            subtitle: handoutSubtitle(handout))
                    .toileRow()
                    .tag(handout.id)
                }
                #if os(iOS)
                .environment(\.editMode, .constant(.active))
                #endif
            } else {
                List(filtered, id: \.id, selection: Binding(
                    get: { selection?.id },
                    set: { id in selection = filtered.first { $0.id == id } }
                )) { handout in
                    row(for: handout)
                }
            }
        }
        #if os(iOS)
        // Leaving Select, however it was left, drops the ticks.
        .onChange(of: isSelecting) { _, on in if !on { picked = [] } }
        .toolbar {
            if isSelecting {
                ToolbarItem(placement: .bottomBar) {
                    Menu {
                        moveItems(for: filtered.filter { picked.contains($0.id) })
                    } label: {
                        Label("Move to Project\u{2026}", systemImage: "folder")
                            .labelStyle(.titleAndIcon)
                    }
                    .disabled(picked.isEmpty)
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) {
                    Button("Move to Trash", systemImage: "trash", role: .destructive) {
                        for handout in filtered where picked.contains(handout.id) { moveToTrash(handout) }
                        picked = []
                        isSelecting = false
                    }
                    .disabled(picked.isEmpty)
                }
            }
        }
        #endif
        .sheet(isPresented: Binding(get: { !movingToNewProject.isEmpty },
                                    set: { if !$0 { movingToNewProject = [] } })) {
            ProjectSheet(project: nil) { name, symbol in
                let project = Project(name: name, symbol: symbol, order: projects.count)
                context.insert(project)
                move(movingToNewProject, to: project)
                movingToNewProject = []
            }
        }
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "No handouts yet" : "No matches",
                    systemImage: "doc.text",
                    description: Text(search.isEmpty
                                      ? "Use the plus button in the toolbar — blank, or from a measurement template."
                                      : "Nothing here matches that."))
            }
        }
        .pdfSaveDialog($pdfToSave) { exportResult = $0 }
        .alert("Toile", isPresented: Binding(
            get: { exportResult != nil },
            set: { if !$0 { exportResult = nil } }
        )) {
            Button("OK", role: .cancel) { exportResult = nil }
        } message: { Text(exportResult ?? "") }
    }

    @ViewBuilder
    /// Tags, then the date, then "imported" if it came from a file — one quiet line.
    private func handoutSubtitle(_ handout: Handout) -> String {
        var parts: [String] = []
        if !handout.tags.isEmpty { parts.append(handout.tags.map { "#\($0)" }.joined(separator: " ")) }
        parts.append(handout.updatedAt.formatted(.dateTime.day().month().year()))
        if handout.origin == .imported { parts.append("imported") }
        return parts.joined(separator: "  ·  ")
    }

    private func row(for handout: Handout) -> some View {
        ListRow(handout.title.isEmpty ? "Untitled" : handout.title,
                subtitle: handoutSubtitle(handout)) {
            // What kind of page it is, told at a glance: a pattern card, a fitting,
            // a collection, and so on. Worked out in HandoutKind, not here.
            Image(handout.kind.iconAsset)
                .resizable().scaledToFit()
                .frame(width: 24, height: 24)
                .frame(width: 26)
                .accessibilityLabel(handout.kind.title)
        }
        .toileRow(selected: selection?.id == handout.id)
        .tag(handout.id)
        .contextMenu { menu(for: handout) }
        // Drag onto a project on the home screen or in the sidebar to file it there.
        .draggable("handout:\(handout.id.uuidString)")
    }

    /// One menu for a handout, whether it is shown as a row or as a card.
    @ViewBuilder
    private func menu(for handout: Handout) -> some View {
        RenameButton(handout.title) { renaming = $0 } apply: { handout.title = $0; handout.updatedAt = .now }
        Menu("Move to Project", systemImage: "folder") { moveItems(for: [handout]) }
        Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(handout) }
        Button("Export as PDF\u{2026}", systemImage: "square.and.arrow.up") {
            switch HandoutExport.pdfFile(for: handout, library: library, context: context) {
            case .success(let file): pdfToSave = file
            case .failure(let error): exportResult = "Export failed: \(error.localizedDescription)"
            }
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) { moveToTrash(handout) }
    }

    /// Every project, the one it is in ticked, then No Project and New Project….
    /// Shared by a single handout's menu and the Select bar's Move button.
    @ViewBuilder
    private func moveItems(for handouts: [Handout]) -> some View {
        let current: UUID? = handouts.count == 1 ? handouts[0].project?.id : nil
        ForEach(projects, id: \.id) { project in
            Button { move(handouts, to: project) } label: {
                if project.id == current {
                    Label(project.name, systemImage: "checkmark")
                } else {
                    ToileIconLabel(project.name, icon: project.symbol)
                }
            }
        }
        if !projects.isEmpty { Divider() }
        Button("No Project", systemImage: "folder.badge.minus") { move(handouts, to: nil) }
            .disabled(handouts.allSatisfy { $0.project == nil })
        Button("New Project\u{2026}", systemImage: "folder.badge.plus") { movingToNewProject = handouts }
    }

    /// Files handouts under a project (or none). Out of the Inbox too, since filing
    /// is what the Inbox is waiting for.
    private func move(_ handouts: [Handout], to project: Project?) {
        for handout in handouts {
            handout.project = project
            handout.inInbox = false
        }
        // In a project's own list, what moved out leaves the list at once, so the
        // open page closes rather than showing something no longer here.
        if let projectID, project?.id != projectID,
           let open = selection, handouts.contains(where: { $0.id == open.id }) {
            selection = nil
        }
        picked = []
        isSelecting = false
    }

    /// The same copy the page makes, so right-clicking in the list is not a lesser
    /// version of the same command.
    private func duplicate(_ handout: Handout) {
        HandoutActions.duplicate(handout, in: context)
    }

    /// Nothing is destroyed here: it goes to the Trash and waits there.
    private func moveToTrash(_ handout: Handout) {
        if selection?.id == handout.id { selection = nil }
        handout.moveToTrash()
    }
}

struct AssetListView: View {
    let kind: AssetKind
    let library: LibraryStore
    let search: String
    @Query private var assets: [Asset]

    init(kind: AssetKind, library: LibraryStore, search: String) {
        self.kind = kind
        self.library = library
        self.search = search
        let raw = kind.rawValue
        _assets = Query(filter: #Predicate<Asset> { $0.kindRaw == raw },
                        sort: [SortDescriptor(\.addedAt, order: .reverse)])
    }

    private func assetSubtitle(_ asset: Asset) -> String {
        var parts = [ByteCountFormatter.string(fromByteCount: Int64(asset.byteSize), countStyle: .file)]
        if !library.isDownloaded(asset.relativePath) { parts.append("in iCloud") }
        if asset.transcript != nil { parts.append("transcribed") }
        return parts.joined(separator: "  ·  ")
    }

    private var filtered: [Asset] {
        guard !search.isEmpty else { return assets }
        let needle = search.lowercased()
        return assets.filter {
            $0.originalFilename.lowercased().contains(needle)
            || ($0.transcript?.lowercased().contains(needle) ?? false)
        }
    }

    var body: some View {
        List(filtered, id: \.id) { asset in
            ListRow(asset.originalFilename, subtitle: assetSubtitle(asset)) {
                RowIcon(asset.kind == .video ? "play.rectangle" : "doc")
            }
            .toileRow()
        }
        .overlay { if filtered.isEmpty { ContentUnavailableView("Nothing here yet", systemImage: "play.rectangle") } }
    }
}

/// Saved links in one place: Media, or the Inbox. Each row can be
/// dragged onto a section in the sidebar to file it.
struct ReadLaterListView: View {
    let search: String
    let place: LinkPlace
    var mode: ListViewMode = .list
    /// Only one plays at a time; starting another stops the first.
    @State private var playing: UUID? = nil
    @State private var renaming: RenameRequest?
    @Query private var items: [ReadLaterItem]

    init(search: String, sort: LibrarySort, ascending: Bool, place: LinkPlace, mode: ListViewMode = .list) {
        self.search = search
        self.place = place
        self.mode = mode
        let order: SortOrder = ascending ? .forward : .reverse
        let sortBy: [SortDescriptor<ReadLaterItem>]
        switch sort {
        case .name: sortBy = [SortDescriptor(\.title, order: order)]
        // A saved link has one date — when you saved it — so both date choices use it.
        case .dateCreated, .dateModified: sortBy = [SortDescriptor(\.addedAt, order: order)]
        }
        _items = Query(FetchDescriptor<ReadLaterItem>(
            predicate: #Predicate<ReadLaterItem> { $0.deletedAt == nil },
            sortBy: sortBy))
    }

    private var filtered: [ReadLaterItem] {
        let here = items.filter { $0.place == place }
        guard !search.isEmpty else { return here }
        let needle = search.lowercased()
        return here.filter {
            $0.title.lowercased().contains(needle) || ($0.note?.lowercased().contains(needle) ?? false)
        }
    }

    var body: some View {
        Group {
            if mode == .gallery {
                ScrollView {
                    LinkGallery(items: filtered) { item in
                        RenameButton(item.title) { renaming = $0 } apply: { item.title = $0 }
                        LinkFilingMenu(item: item)
                    }
                    .padding(16)
                }
            } else {
                List {
                    ForEach(filtered, id: \.id) { item in
                        LinkRow(item: item, playing: $playing).toileRow()
                    }
                }
            }
        }
        .renameAlert($renaming)
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView("Nothing saved yet", systemImage: "bookmark",
                                       description: Text("Press + to save an article or a video, or share one to Toile from another app."))
            }
        }
    }
}

/// Tutorials: video links you saved or shared, and video files you imported.
struct TutorialsListView: View {
    @State private var renaming: RenameRequest?
    let library: LibraryStore
    let search: String
    var mode: ListViewMode = .list
    @State private var playing: UUID? = nil
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt == nil && $0.placeRaw == "tutorials" },
           sort: \ReadLaterItem.addedAt, order: .reverse)
    private var links: [ReadLaterItem]
    @Query(filter: #Predicate<Asset> { $0.kindRaw == "video" }, sort: \Asset.addedAt, order: .reverse)
    private var files: [Asset]

    private func matches(_ text: String) -> Bool {
        search.isEmpty || text.lowercased().contains(search.lowercased())
    }

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        let shownLinks = links.filter { matches($0.title) }
        let shownFiles = files.filter { matches($0.originalFilename) || matches($0.transcript ?? "") }
        Group {
        if mode == .gallery {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if !shownLinks.isEmpty {
                        Text("Video links").font(.toile(.headline))
                        LinkGallery(items: shownLinks) { item in
                            RenameButton(item.title) { renaming = $0 } apply: { item.title = $0 }
                            LinkFilingMenu(item: item)
                        }
                    }
                    if !shownFiles.isEmpty {
                        Text("Video files").font(.toile(.headline))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 16, alignment: .top)],
                                  alignment: .leading, spacing: 20) {
                            ForEach(shownFiles, id: \.id) { asset in
                                VideoFileCard(asset: asset, library: library)
                                    .contextMenu {
                                        RenameButton(asset.originalFilename) { renaming = $0 } apply: { asset.originalFilename = $0 }
                                    }
                            }
                        }
                    }
                }
                .padding(16)
            }
        } else {
        List {
            if !shownLinks.isEmpty {
                Section("Video links") {
                    ForEach(shownLinks, id: \.id) { LinkRow(item: $0, playing: $playing).toileRow() }
                }
            }
            if !shownFiles.isEmpty {
                Section("Video files") {
                    ForEach(shownFiles, id: \.id) { asset in
                        ListRow(asset.originalFilename,
                                subtitle: ByteCountFormatter.string(fromByteCount: Int64(asset.byteSize), countStyle: .file)) {
                            RowIcon("play.rectangle")
                        }
                        .toileRow()
                        .contextMenu {
                            RenameButton(asset.originalFilename) { renaming = $0 } apply: { asset.originalFilename = $0 }
                        }
                    }
                }
            }
        }
        }
        }
        .overlay {
            if shownLinks.isEmpty && shownFiles.isEmpty {
                ContentUnavailableView("No tutorials yet", systemImage: "play.rectangle",
                                       description: Text("Share a video to Toile, save a link with +, or drag one here from the Inbox."))
            }
        }
    }
}

/// What was shared to Toile and not yet filed: links, and PDFs that became
/// handouts. Drag a row onto a section or project in the sidebar to file it.
struct InboxListView: View {
    @State private var renaming: RenameRequest?
    let search: String
    @Binding var selection: Handout?
    var mode: ListViewMode = .list
    var onOpen: (Handout) -> Void = { _ in }
    var library: LibraryStore? = nil
    @State private var playing: UUID? = nil
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt == nil && $0.placeRaw == "inbox" },
           sort: \ReadLaterItem.addedAt, order: .reverse)
    private var links: [ReadLaterItem]
    @Query(filter: #Predicate<Handout> { $0.deletedAt == nil && $0.inInbox == true },
           sort: \Handout.createdAt, order: .reverse)
    private var handouts: [Handout]
    @Query(sort: \Project.order) private var projects: [Project]

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        if mode == .gallery, let library {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if !links.isEmpty {
                        Text("Links").font(.toile(.headline))
                        LinkGallery(items: links) { item in
                            RenameButton(item.title) { renaming = $0 } apply: { item.title = $0 }
                            LinkFilingMenu(item: item)
                        }
                    }
                    if !handouts.isEmpty {
                        Text("Files").font(.toile(.headline))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 230), spacing: 16, alignment: .top)],
                                  alignment: .leading, spacing: 20) {
                            ForEach(handouts, id: \.id) { handout in
                                Button {
                                    selection = handout
                                    onOpen(handout)
                                } label: {
                                    HandoutCard(handout: handout, library: library,
                                                isSelected: selection?.id == handout.id)
                                }
                                .buttonStyle(.plain)
                                .contextMenu { fileMenu(for: handout) }
                                .draggable("handout:\(handout.id.uuidString)")
                            }
                        }
                    }
                }
                .padding(16)
            }
            .overlay { if links.isEmpty && handouts.isEmpty { emptyInbox } }
        } else {
            listContent
        }
    }

    /// What can be done with a file in the Inbox, the same from a row or a card.
    @ViewBuilder
    private func fileMenu(for handout: Handout) -> some View {
        RenameButton(handout.title) { renaming = $0 } apply: { handout.title = $0 }
        Button("File in Handouts", systemImage: "tray.and.arrow.down") { handout.inInbox = false }
        if !projects.isEmpty {
            Menu("File in Project", systemImage: "folder") {
                ForEach(projects, id: \.id) { project in
                    Button {
                        handout.project = project
                        handout.inInbox = false
                    } label: { ToileIconLabel(project.name, icon: project.symbol) }
                }
            }
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) { handout.moveToTrash() }
    }

    private var emptyInbox: some View {
        ContentUnavailableView("Inbox is empty", systemImage: "tray",
                               description: Text("Share an article, a video or a PDF to Toile from another app, and it lands here."))
    }

    @ViewBuilder private var listContent: some View {
        List(selection: $selection) {
            if !links.isEmpty {
                Section("Links") {
                    ForEach(links, id: \.id) { LinkRow(item: $0, playing: $playing).toileRow() }
                }
            }
            if !handouts.isEmpty {
                Section("Files") {
                    ForEach(handouts, id: \.id) { handout in
                        ListRow(handout.title, subtitle: handout.createdAt.formatted(date: .abbreviated, time: .omitted)) {
                            RowIcon("doc.richtext")
                        }
                        .toileRow(selected: selection?.id == handout.id)
                        .tag(Optional(handout))
                        .draggable("handout:\(handout.id.uuidString)")
                        .contextMenu { fileMenu(for: handout) }
                    }
                }
            }
        }
        .overlay {
            if links.isEmpty && handouts.isEmpty {
                ContentUnavailableView("Inbox is empty", systemImage: "tray",
                                       description: Text("Share an article, a video or a PDF to Toile from another app, and it lands here."))
            }
        }
    }
}

/// One saved link: its headline, where it is from, and buttons to watch or open
/// it. It can be dragged onto a section, or filed from its menu.
struct LinkRow: View {
    @State private var renaming: RenameRequest?
    @Bindable var item: ReadLaterItem
    @Binding var playing: UUID?

    private var isVideo: Bool { item.url.map(LinkDetection.looksLikeVideo) ?? false }

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            ListRow(item.title, subtitle: item.url.map { $0.host()?.replacingOccurrences(of: "www.", with: "") ?? $0.absoluteString },
                    strike: item.isDone && !isVideo) {
                // Articles keep their read circle; videos have none.
                if !isVideo {
                    Button { item.isDone.toggle() } label: {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 15))
                            .frame(width: 22)
                    }
                    .buttonStyle(.plain)
                    .help(item.isDone ? "Mark as not done" : "Mark as done")
                }
            } trailing: {
                HStack(spacing: DS.Space.m) {
                    if let url = item.url, LinkDetection.isEmbeddable(url) {
                        Button {
                            playing = (playing == item.id) ? nil : item.id
                        } label: {
                            Image(systemName: playing == item.id ? "chevron.up" : "play.circle")
                        }
                        .buttonStyle(.plain)
                        .help("Watch here")
                    }
                    if let url = item.url {
                        Link(destination: url) { Image(systemName: "arrow.up.right.square") }
                            .help("Open in the browser")
                    }
                }
                .foregroundStyle(Color.secondary)
            }
            if playing == item.id,
               let url = item.url,
               let embed = LinkDetection.embedURL(for: url) {
                EmbeddedVideoView(url: embed)
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card))
                    .padding(.bottom, DS.Space.s)
            }
        }
        .draggable("link:\(item.id.uuidString)")
        .swipeActions {
            Button(role: .destructive) { item.moveToTrash() } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            RenameButton(item.title) { renaming = $0 } apply: { item.title = $0 }
            LinkFilingMenu(item: item)
        }
        .task { await Headlines.fill(item) }
    }
}

/// "Move to…" for a link, wherever it is shown: the menu way to do what dragging
/// does, which matters on a phone.
struct LinkFilingMenu: View {
    let item: ReadLaterItem
    var body: some View {
        if item.place != .tutorials {
            Button { item.file(in: .tutorials) } label: { Label("Move to Tutorials", systemImage: "play.rectangle") }
        }
        if item.place != .readLater {
            Button { item.file(in: .readLater) } label: { Label("Move to Media", systemImage: "bookmark") }
        }
        if item.place != .inbox {
            Button { item.file(in: .inbox) } label: { Label("Move to Inbox", systemImage: "tray") }
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) { item.moveToTrash() }
    }
}

#if os(iOS)
/// A shared thing shown right on the home screen, to drag onto a section.
struct InboxHomeRow: View {
    @State private var renaming: RenameRequest?
    var link: ReadLaterItem? = nil
    var handout: Handout? = nil
    var onOpen: () -> Void = {}
    @Environment(\.openURL) private var openURL
    @Query(sort: \Project.order) private var projects: [Project]

    init(link: ReadLaterItem) { self.link = link }
    init(handout: Handout, onOpen: @escaping () -> Void) { self.handout = handout; self.onOpen = onOpen }

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        Button {
            if let url = link?.url { openURL(url) } else { onOpen() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 18))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(link?.title ?? handout?.title ?? "")
                        .font(DS.homeRowTitle)
                        .lineLimit(2)
                        .foregroundStyle(Color.primary)
                    Text(source).font(.toile(.footnote)).foregroundStyle(Color.secondary)
                }
            }
        }
        .draggable(payload)
        .contextMenu {
            if let link {
                RenameButton(link.title) { renaming = $0 } apply: { link.title = $0 }
                LinkFilingMenu(item: link)
            }
            if let handout {
                RenameButton(handout.title) { renaming = $0 } apply: { handout.title = $0 }
                Button("File in Handouts", systemImage: "tray.and.arrow.down") { handout.inInbox = false }
                if !projects.isEmpty {
                    Menu("File in Project", systemImage: "folder") {
                        ForEach(projects, id: \.id) { project in
                            Button { handout.project = project; handout.inInbox = false } label: {
                                ToileIconLabel(project.name, icon: project.symbol)
                            }
                        }
                    }
                }
                Divider()
                Button("Move to Trash", systemImage: "trash", role: .destructive) { handout.moveToTrash() }
            }
        }
    }

    private var payload: String {
        if let link { return "link:\(link.id.uuidString)" }
        return "handout:\(handout?.id.uuidString ?? "")"
    }
    private var symbol: String {
        if let link { return link.kind == .video ? "play.rectangle.fill" : "doc.richtext.fill" }
        return "doc.fill"
    }
    private var source: String {
        if let url = link?.url { return url.host()?.replacingOccurrences(of: "www.", with: "") ?? "Link" }
        return "PDF"
    }
}
#endif

/// Paste a link, get it saved. The kind is worked out from the address, so a YouTube
/// link lands as something to watch without being told.
struct AddLinkSheet: View {
    let onAdd: (String, URL, ReadLaterKind) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @State private var title = ""
    @State private var touchedTitle = false

    private var url: URL? { LinkDetection.normalizedURL(from: pasted) }

    var body: some View {
        SheetLayout("Save a link") {

            TextField("Paste a link", text: $pasted)
                .textFieldStyle(.roundedBorder)
                .onChange(of: pasted) { _, _ in
                    guard !touchedTitle, let url else { return }
                    title = LinkDetection.suggestedTitle(for: url)
                }

            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)
                .onChange(of: title) { _, _ in touchedTitle = true }

            if !pasted.isEmpty && url == nil {
                Label("That does not look like a web address.", systemImage: "exclamationmark.triangle")
                    .font(.toile(.caption))
                    .foregroundStyle(.orange)
            } else if let url {
                Label(LinkDetection.looksLikeVideo(url) ? "Saved as something to watch"
                                                        : "Saved as something to read",
                      systemImage: LinkDetection.looksLikeVideo(url) ? "play.rectangle" : "doc.text")
                    .font(.toile(.caption))
                    .foregroundStyle(.secondary)
            }
        } buttons: {
            Button("Cancel") { dismiss() }
            Button("Save") {
                guard let url else { return }
                let kind: ReadLaterKind = LinkDetection.looksLikeVideo(url) ? .video : .article
                onAdd(title.isEmpty ? LinkDetection.suggestedTitle(for: url) : title, url, kind)
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(url == nil)
        }
        #if os(macOS)
        .frame(minWidth: 420)
        #endif
    }
}

/// Making or renaming a project. Kept deliberately small: a name and a symbol.
struct ProjectSheet: View {
    let project: Project?
    let onSave: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var symbol = "folder"
    @State private var loaded = false

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        sheet
            .onAppear {
                guard !loaded else { return }
                name = project?.name ?? ""
                symbol = project?.symbol ?? "folder"
                loaded = true
            }
    }

    #if os(iOS)
    /// iPhone and iPad: Apple's own sheet, as in Reminders' list info. A bar with
    /// Cancel and Done, the chosen icon large above the name, and the icon picker
    /// filling the rest.
    private var sheet: some View {
        NavigationStack {
            VStack(spacing: 14) {
                ToileIconView(name: symbol, size: 46, symbolColor: .white)
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(ToileIcons.isDrawn(symbol)
                                              ? Color.primary.opacity(0.08) : Color.accentColor))
                    .accessibilityHidden(true)
                TextField("Project Name", text: $name)
                    .font(.toile(.title3).bold())
                    .multilineTextAlignment(.center)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                IconPicker(selection: $symbol, height: nil)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .frame(maxHeight: .infinity, alignment: .top)
            .navigationTitle(project == nil ? "New Project" : "Rename Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
        }
        // Full height on iPhone, a form-sized card on iPad.
        .presentationDetents([.large])
        .presentationSizing(.form)
    }
    #else
    /// The Mac keeps its compact sheet with the buttons at the bottom right.
    private var sheet: some View {
        SheetLayout(project == nil ? "New project" : "Rename project") {
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)

            Text("Icon").font(.toile(.caption)).foregroundStyle(Color.secondary)
            IconPicker(selection: $symbol, height: 240)
        } buttons: {
            Button("Cancel") { dismiss() }
            Button("Save", action: save)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
        }
        .frame(minWidth: 380)
    }
    #endif

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        onSave(trimmed, symbol)
        dismiss()
    }
}

// MARK: - drawing references

/// A gallery rather than a list: references are looked at, not read.
struct ReferenceGridView: View {
    @State private var renaming: RenameRequest?
    let library: LibraryStore
    let search: String
    let projectID: UUID?
    @Binding var selection: ReferenceItem?

    @Environment(\.modelContext) private var context
    @Query private var items: [ReferenceItem]

    init(library: LibraryStore, search: String, projectID: UUID?,
         sort: LibrarySort, ascending: Bool, selection: Binding<ReferenceItem?>) {
        self.library = library
        self.search = search
        self.projectID = projectID
        self._selection = selection
        let order: SortOrder = ascending ? .forward : .reverse
        let sortBy: [SortDescriptor<ReferenceItem>]
        switch sort {
        case .name: sortBy = [SortDescriptor(\.title, order: order)]
        // A reference has one date — when you added it — so both date choices use it.
        case .dateCreated, .dateModified: sortBy = [SortDescriptor(\.addedAt, order: order)]
        }
        _items = Query(FetchDescriptor<ReferenceItem>(
            predicate: #Predicate<ReferenceItem> { $0.deletedAt == nil },
            sortBy: sortBy))
    }

    private let columns = [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: DS.Space.m)]

    private var filtered: [ReferenceItem] {
        var out = items
        if let projectID { out = out.filter { $0.project?.id == projectID } }
        guard !search.isEmpty else { return out }
        let needle = search.lowercased()
        return out.filter { $0.searchText.lowercased().contains(needle) }
    }

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: DS.Space.m) {
                ForEach(filtered, id: \.id) { item in
                    ReferenceTile(item: item, library: library, isSelected: selection?.id == item.id)
                        .onTapGesture { selection = item }
                        .contextMenu {
                            RenameButton(item.title) { renaming = $0 } apply: { item.title = $0 }
                            Button(item.isFavorite ? "Remove star" : "Star",
                                   systemImage: item.isFavorite ? "star.slash" : "star") {
                                item.isFavorite.toggle()
                            }
                            Button("Move to Trash", systemImage: "trash", role: .destructive) {
                                // Only the card goes; the image stays in Originals.
                                if selection?.id == item.id { selection = nil }
                                item.moveToTrash()
                            }
                        }
                }
            }
            .padding(DS.Space.m)
        }
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "No references yet" : "No matches",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text(search.isEmpty
                                      ? "Drag images in, or press + at the top of the list."
                                      : "Nothing here matches that."))
            }
        }
    }
}

struct ReferenceTile: View {
    @Bindable var item: ReferenceItem
    let library: LibraryStore
    var isSelected = false

    @Environment(\.modelContext) private var context
    @State private var data: Data?

    var body: some View {
        MediaTile(image: data.flatMap(PlatformImage.init(data:)).map(Image.init(platformImage:)),
                  title: item.title,
                  isSelected: isSelected,
                  badge: item.isFavorite ? "star.fill" : nil)
            .task { await load() }
    }

    private func load() async {
        guard data == nil, let id = item.assetID,
              let asset = try? context.fetch(
                FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
        else { return }
        data = try? Data(contentsOf: library.url(forRelativePath: asset.relativePath))
    }
}

/// The reference filling the detail pane: the same title and chips as a handout
/// page, the picture as large as the pane allows, and a note underneath.
struct ReferenceDetailView: View {
    @Bindable var item: ReferenceItem
    let library: LibraryStore

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<ReferenceItem> { $0.deletedAt == nil }) private var allReferences: [ReferenceItem]
    @State private var data: Data?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                PageTitleField(text: $item.title)
                FlowLayout(spacing: DS.Space.s) {
                    Button { item.isFavorite.toggle() } label: {
                        Label(item.isFavorite ? "Starred" : "Star",
                              systemImage: item.isFavorite ? "star.fill" : "star")
                            .chip(tinted: false, muted: !item.isFavorite)
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    ForEach(item.tags, id: \.self) { tag in
                        TagChip(tag: tag) { item.tags.removeAll { $0 == tag } }
                    }
                    AddTagChip(tags: $item.tags,
                               suggestions: Tags.inUse(allReferences.map(\.tags)))
                }
            }

            Group {
                if let data, let image = PlatformImage(data: data) {
                    Image(platformImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            TextField("Add a note: what is this for?", text: Binding(
                get: { item.note ?? "" },
                set: { item.note = $0.isEmpty ? nil : $0 }
            ), axis: .vertical)
            .textFieldStyle(.plain)
            .font(.toile(.body))
            .lineLimit(1...4)
        }
        .padding(DS.pageMargin)
        .task {
            guard data == nil, let id = item.assetID,
                  let asset = try? context.fetch(
                    FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
            else { return }
            data = try? Data(contentsOf: library.url(forRelativePath: asset.relativePath))
        }
    }
}

// MARK: - the Trash

/// One thing in the Trash, whichever kind it is, reduced to what the list shows.
enum TrashedItem: Identifiable {
    case handout(Handout)
    case reference(ReferenceItem)
    case readLater(ReadLaterItem)
    case template(BlockTemplate)
    case sewing(SewingOrder)

    var id: UUID {
        switch self {
        case .sewing(let item): return item.id
        case .template(let item): return item.id
        case .handout(let item): return item.id
        case .reference(let item): return item.id
        case .readLater(let item): return item.id
        }
    }

    var title: String {
        let raw: String
        switch self {
        case .handout(let item): raw = item.title
        case .reference(let item): raw = item.title
        case .readLater(let item): raw = item.title
        case .template(let item): raw = item.name
        case .sewing(let item): raw = item.name
        }
        return raw.isEmpty ? "Untitled" : raw
    }

    /// Said plainly on the row, because a mixed list of three kinds of thing is
    /// otherwise a guessing game.
    var kindLabel: String {
        switch self {
        case .handout: return "Handout"
        case .reference: return "Reference"
        case .readLater: return "Saved link"
        case .template: return "Template"
        case .sewing(let item): return item.isTemplate ? "Sewing order" : "Garment"
        }
    }

    var symbol: String {
        switch self {
        case .handout: return "doc.text"
        case .reference: return "photo.on.rectangle.angled"
        case .readLater: return "bookmark"
        case .template: return "square.on.square"
        case .sewing: return "scissors"
        }
    }

    /// Only ever read for things already in the Trash, so the fallback never shows.
    var deletedAt: Date {
        switch self {
        case .handout(let item): return item.deletedAt ?? .distantPast
        case .reference(let item): return item.deletedAt ?? .distantPast
        case .readLater(let item): return item.deletedAt ?? .distantPast
        case .template(let item): return item.deletedAt ?? .distantPast
        case .sewing(let item): return item.deletedAt ?? .distantPast
        }
    }
}

/// Everything deleted but not yet gone. Nothing here is editable: it either goes back
/// to where it came from, or it goes for good.
struct TrashListView: View {
    @Environment(\.modelContext) private var context
    @State private var confirmingEmpty = false

    @Query(filter: #Predicate<Handout> { $0.deletedAt != nil })
    private var handouts: [Handout]
    @Query(filter: #Predicate<ReferenceItem> { $0.deletedAt != nil })
    private var references: [ReferenceItem]
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt != nil })
    private var readLater: [ReadLaterItem]
    @Query(filter: #Predicate<BlockTemplate> { $0.deletedAt != nil })
    private var templates: [BlockTemplate]
    @Query(filter: #Predicate<SewingOrder> { $0.deletedAt != nil })
    private var sewing: [SewingOrder]

    /// Three kinds in one list, so the order is worked out here rather than by the
    /// fetch: most recently deleted first.
    private var items: [TrashedItem] {
        let merged = handouts.map(TrashedItem.handout)
            + references.map(TrashedItem.reference)
            + readLater.map(TrashedItem.readLater)
            + templates.map(TrashedItem.template)
            + sewing.map(TrashedItem.sewing)
        return merged.sorted { $0.deletedAt > $1.deletedAt }
    }

    var body: some View {
        List {
            ForEach(items) { item in
                row(for: item)
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Trash is empty", systemImage: "trash",
                                       description: Text("Anything you delete waits here until you empty it."))
            }
        }
        .toolbar {
            // Top right, where plus and sort sit in the other sections.
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) { confirmingEmpty = true } label: {
                    Label("Empty Trash", systemImage: "trash.slash")
                }
                .disabled(items.isEmpty)
                .help("Delete everything in the Trash for good")
            }
        }
        .confirmationDialog("Empty the Trash?", isPresented: $confirmingEmpty, titleVisibility: .visible) {
            Button(emptyButtonTitle, role: .destructive) { empty() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This cannot be undone. Files you imported stay where they are, in Toile/Originals.")
        }
    }

    private var emptyButtonTitle: String {
        items.count == 1 ? "Delete 1 item" : "Delete \(items.count) items"
    }

    @ViewBuilder
    private func row(for item: TrashedItem) -> some View {
        ListRow(item.title,
                subtitle: "\(item.kindLabel)  ·  deleted \(item.deletedAt.formatted(.dateTime.day().month().year()))") {
            RowIcon(item.symbol)
        }
        .toileRow()
        .contextMenu {
            Button("Put Back", systemImage: "arrow.uturn.backward") { putBack(item) }
            Divider()
            Button("Delete Permanently", systemImage: "trash.slash", role: .destructive) { destroy(item) }
        }
    }

    private func putBack(_ item: TrashedItem) {
        switch item {
        case .handout(let handout): handout.putBack()
        case .reference(let reference): reference.putBack()
        case .readLater(let saved): saved.putBack()
        case .template(let template): template.putBack()
        case .sewing(let garment): garment.putBack()
        }
    }

    private func empty() {
        for item in items { destroy(item) }
    }

    /// The only real delete in the app, along with Delete Permanently. A handout's
    /// blocks go with it by cascade — but the file it was imported from does not:
    /// Originals is write-protected on purpose, and emptying the Trash removes the
    /// record, never the source file.
    private func destroy(_ item: TrashedItem) {
        switch item {
        case .handout(let handout): context.delete(handout)
        case .reference(let reference): context.delete(reference)
        case .readLater(let saved): context.delete(saved)
        case .template(let template): context.delete(template)
        case .sewing(let garment): context.delete(garment)
        }
    }
}


/// The bar along the bottom of the page, after the one in Things: a few quiet
/// icons spread evenly across the width.
///
/// It sits outside the handout, so the block buttons send a request and whichever
/// handout is open answers it — the same way the File menu works. With nothing
/// open they are dimmed; Import works either way.

/// What + adds to a handout page. One list, used by the Mac's bottom bar and by the
/// iPhone and iPad toolbar, so the two cannot drift apart.
struct AddBlockMenuItems: View {
    let canEdit: Bool
    var templates: [BlockTemplate] = []
    let onImport: () -> Void
    /// Photo Library, where there is one: nil leaves it out (the Mac).
    var onPhotos: (() -> Void)? = nil
    /// Changes when the clipboard may have; only here so the menu redraws.
    var clipboardVersion = 0

    var body: some View {
        // Write
        Group {
            Button("Text", systemImage: "text.alignleft") { request("text") }
            Button("Heading", systemImage: "textformat.size.larger") { request("heading") }
            Button("Divider", systemImage: "minus") { request("divider") }
        }
        .disabled(!canEdit)
        Divider()
        // Sewing
        Group {
            Menu("Measurements", systemImage: "ruler") {
                ForEach(MeasurementTemplates.all) { template in
                    Button(template.name, systemImage: "ruler") { request("measurements:\(template.id)") }
                }
            }
            Button("Table", systemImage: "tablecells") { request("table") }
            Button("Sewing Order", systemImage: "scissors") { request("sewing") }
            Button("Looks Board", systemImage: "square.grid.2x2") { request("looks") }
            Button("Timeline", systemImage: "calendar") { request("timeline") }
        }
        .disabled(!canEdit)
        Divider()
        // Add from
        if let onPhotos {
            Button("Photo Library", systemImage: "photo.on.rectangle") { onPhotos() }
                .disabled(!canEdit)
        }
        // Works with no handout open too: each file then becomes a handout.
        Button("Files\u{2026}", systemImage: "folder") { onImport() }
        Button("Link", systemImage: "link") { request("link") }
            .disabled(!canEdit)
        // Paste: one item for whatever is on the clipboard, shown only when
        // there is something it can paste.
        if canEdit, let what = Self.pasteRequest() {
            Divider()
            Button("Paste", systemImage: "doc.on.clipboard") { request(what) }
        }
        if canEdit, !templates.isEmpty {
            Divider()
            Menu("Templates", systemImage: "square.on.square") {
                ForEach(templates, id: \.id) { template in
                    Button(template.name, systemImage: "square.on.square") {
                        request("template:\(template.id.uuidString)")
                    }
                }
            }
        }
    }

    /// Blocks copied in Toile come first; otherwise a picture; nil when the
    /// clipboard holds neither. Asking what kinds of thing are on the clipboard
    /// does not read it, so no paste prompt appears.
    static func pasteRequest() -> String? {
        #if os(macOS)
        let board = NSPasteboard.general
        if board.availableType(from: [NSPasteboard.PasteboardType(BlockClip.pasteboardType)]) != nil {
            return "pasteBlock"
        }
        if board.canReadObject(forClasses: [NSImage.self], options: nil) { return "pasteImage" }
        return nil
        #else
        let board = UIPasteboard.general
        if board.contains(pasteboardTypes: [BlockClip.pasteboardType]) { return "pasteBlock" }
        if board.hasImages { return "pasteImage" }
        return nil
        #endif
    }

    private func request(_ what: String) {
        NotificationCenter.default.post(name: .toileAddBlockRequested, object: what)
    }
}

private struct PageBottomBar: View {
    let canEdit: Bool
    var templates: [BlockTemplate] = []
    let onImport: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            // Clustered in the middle at even steps, as in Things, rather than
            // spread across the whole width where they drift apart.
            HStack(spacing: 86) {
                Menu {
                    AddBlockMenuItems(canEdit: canEdit, templates: templates, onImport: onImport)
                } label: {
                    icon("plus")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Add a block")

                #if os(macOS)
                // On the Mac a pointer can hover for each button's name, so the two
                // shortcuts stay. On iPhone and iPad one plus holds everything, named,
                // rather than three unlabelled icons that all add something.
                Button { request("heading") } label: { icon("textformat.size.larger") }
                    .disabled(!canEdit)
                    .help("Add a heading")

                Button(action: onImport) { icon("square.and.arrow.down") }
                    .help("Bring in a PDF, Word file, image or video")
                #endif
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
        }
        // The page's own colour, not nothing: without a backing the page scrolled
        // through the icons. Same tone as the page, so it still reads as one surface.
        .background(DS.Palette.background)
    }

    /// Every icon drawn the same way, so the menu's plus matches the buttons.
    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Color.primary.opacity(0.78))
            .frame(width: 30, height: 30)
            .contentShape(Rectangle())
    }

    private func request(_ what: String) {
        NotificationCenter.default.post(name: .toileAddBlockRequested, object: what)
    }
}


// MARK: - templates

/// Every template: the forms that come with the app, then the ones you saved.
struct TemplateListView: View {
    @State private var renaming: RenameRequest?
    let search: String
    @Binding var selection: BlockTemplate?
    @Binding var builtIn: MeasurementTemplate?
    @Binding var page: PageTemplate?
    @Query(filter: #Predicate<BlockTemplate> { $0.deletedAt == nil }, sort: \BlockTemplate.name)
    private var templates: [BlockTemplate]

    private func matches(_ text: String) -> Bool {
        search.isEmpty || text.lowercased().contains(search.lowercased())
    }
    private var builtIns: [MeasurementTemplate] {
        MeasurementTemplates.builtIns.filter { matches($0.name) }
    }
    private var pages: [PageTemplate] {
        PageTemplates.all.filter { matches($0.name) }
    }
    private var yours: [BlockTemplate] {
        templates.filter { matches($0.name) || matches($0.text ?? "") }
    }

    /// One selection for every kind: "page:<id>", "builtin:<id>" or a saved
    /// template's UUID.
    private var selectionID: Binding<String?> {
        Binding(
            get: {
                selection?.id.uuidString ?? builtIn.map { "builtin:" + $0.id } ?? page.map { "page:" + $0.id }
            },
            set: { id in
                selection = nil; builtIn = nil; page = nil
                guard let id else { return }
                if id.hasPrefix("page:") {
                    page = PageTemplates.all.first { "page:" + $0.id == id }
                } else if id.hasPrefix("builtin:") {
                    builtIn = MeasurementTemplates.builtIns.first { "builtin:" + $0.id == id }
                } else {
                    selection = templates.first { $0.id.uuidString == id }
                }
            })
    }

    var body: some View {
        bodyContent.renameAlert($renaming)
    }

    @ViewBuilder private var bodyContent: some View {
        List(selection: selectionID) {
            if !builtIns.isEmpty || !pages.isEmpty {
                Section("Built in") {
                    ForEach(pages) { template in
                        ListRow(template.name, subtitle: "Page") { RowIcon(template.symbol) }
                            .toileRow(selected: selectionID.wrappedValue == "page:" + template.id)
                            .tag("page:" + template.id)
                    }
                    ForEach(builtIns) { template in
                        ListRow(template.name, subtitle: "Measurements") { RowIcon("ruler") }
                            .toileRow(selected: selectionID.wrappedValue == "builtin:" + template.id)
                            .tag("builtin:" + template.id)
                    }
                }
            }
            Section("Yours") {
                ForEach(yours, id: \.id) { template in
                    ListRow(template.name.isEmpty ? "Untitled template" : template.name,
                            subtitle: template.kind.label) {
                        RowIcon(TemplateDetailView.symbol(for: template.kind))
                    }
                    .toileRow(selected: selectionID.wrappedValue == template.id.uuidString)
                    .tag(template.id.uuidString)
                    .contextMenu {
                        RenameButton(template.name) { renaming = $0 } apply: { template.name = $0 }
                        Button("Move to Trash", systemImage: "trash", role: .destructive) {
                            if selection?.id == template.id { selection = nil }
                            template.moveToTrash()
                        }
                    }
                }
                if yours.isEmpty && search.isEmpty {
                    Text("Save any block as a template from its ⋯ menu.")
                        .font(.toile(.caption))
                        .foregroundStyle(Color.secondary)
                        .toileRow()
                }
            }
        }
    }
}

/// A form that comes with the app. It cannot be renamed or deleted; using it, or
/// saving a changed copy from a handout, is how you make your own version.
struct BuiltInTemplateView: View {
    let template: MeasurementTemplate

    var body: some View {
        PageColumn {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                Text(template.name).font(.toile(.largeTitle))
                Label("Built in · Measurements", systemImage: "ruler")
                    .chip(tinted: false, muted: true)
                    .fixedSize()
            }
            if !template.detail.isEmpty {
                Text(template.detail).font(.toile(.body)).foregroundStyle(Color.secondary)
            }
            Divider()
            SheetPreview(sheet: template.sheet)
            Text("Start a handout from it with + at the top of the list, or add it to a page with + in the bottom bar.")
                .font(.toile(.caption))
                .foregroundStyle(Color.secondary)
                .padding(.top, DS.Space.s)
        }
    }
}

/// A measurement sheet shown read-only: each row with its formula in words, or the
/// number it holds, or a dash.
struct SheetPreview: View {
    let sheet: MeasurementSheet

    var body: some View {
        let solution = sheet.solve()
        VStack(alignment: .leading, spacing: DS.Space.s) {
            ForEach(sheet.rows, id: \.id) { row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.label)
                    Spacer(minLength: DS.Space.m)
                    Text(row.formula.map { FormulaDisplay.humanReadable($0, in: sheet) }
                         ?? sheet.displayText(for: row.key, in: solution))
                        .foregroundStyle(Color.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .font(.toile(.callout))
            }
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
    }
}

/// A template, shown as it will appear when you add it. Only the name is edited
/// here; to change what is in it, add it to a handout, edit it there, and save it
/// again.
struct TemplateDetailView: View {
    @Bindable var template: BlockTemplate

    static func symbol(for kind: BlockKind) -> String {
        switch kind {
        case .heading: return "textformat"
        case .text: return "text.alignleft"
        case .measurements: return "ruler"
        case .link: return "link"
        case .image: return "photo"
        case .video: return "play.rectangle"
        case .attachment: return "paperclip"
        case .divider: return "minus"
        case .table: return "tablecells"
        case .patternCard: return "scissors"
        case .sewing: return "checklist"
        case .looks: return "square.grid.2x2"
        case .timeline: return "calendar"
        }
    }

    var body: some View {
        PageColumn {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                PageTitleField("Template name", text: $template.name)
                Label(template.kind.label, systemImage: Self.symbol(for: template.kind))
                    .chip(tinted: false, muted: true)
                    .fixedSize()
            }
            Divider()
            preview
            Text("Add it to a handout with + in the bottom bar, or from a block's ⋯ ▸ Insert below.")
                .font(.toile(.caption))
                .foregroundStyle(Color.secondary)
                .padding(.top, DS.Space.s)
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch template.kind {
        case .heading:
            Text(template.text ?? "").font(.toile(.title2))
        case .text:
            Text(template.richTextData.flatMap(RichText.decode) ?? AttributedString(template.text ?? ""))
                .font(.toile(.body))
        case .measurements:
            if let sheet = template.sheet { SheetPreview(sheet: sheet) }
        case .link:
            Label(template.urlString ?? "", systemImage: "link").font(.toile(.body))
        case .image, .video, .attachment:
            Text(template.caption?.isEmpty == false ? template.caption! : "Uses the same file each time.")
                .font(.toile(.body))
                .foregroundStyle(Color.secondary)
        case .divider:
            Divider()
        case .table:
            if let table = template.tableData.flatMap(TableData.decode) { TablePreview(table: table) }
        case .patternCard:
            Label("A pattern card, laid out like the printed form.", systemImage: "scissors")
                .font(.toile(.body))
                .foregroundStyle(Color.secondary)
        case .sewing:
            Label("A sewing order block. Pick the garment after adding it.", systemImage: "checklist")
                .font(.toile(.body))
                .foregroundStyle(Color.secondary)
        case .looks:
            Label(template.looksData.flatMap(LooksBoard.decode)?.summary ?? "A board of looks.",
                  systemImage: "square.grid.2x2")
                .font(.toile(.body))
                .foregroundStyle(Color.secondary)
        case .timeline:
            Label("Collection steps counted back from a deadline.", systemImage: "calendar")
                .font(.toile(.body))
                .foregroundStyle(Color.secondary)
        }
    }

}

/// A whole page that comes with the app, such as the pattern card: what is in it,
/// and a button to start a handout from it.
struct PageTemplateView: View {
    let template: PageTemplate
    let onUse: () -> Void

    var body: some View {
        PageColumn {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                Text(template.name).font(.toile(.largeTitle))
                Label("Built in · Page", systemImage: template.symbol)
                    .chip(tinted: false, muted: true)
                    .fixedSize()
            }
            Text(template.summary).font(.toile(.body)).foregroundStyle(Color.secondary)
            Button("New handout from \(template.name)", action: onUse)
                .buttonStyle(.borderedProminent)
            Divider()
            ForEach(template.makeBlocks(), id: \.id) { block in
                switch block.kind {
                case .table:
                    VStack(alignment: .leading, spacing: DS.Space.s) {
                        if let caption = block.caption { Text(caption).font(.toile(.headline)) }
                        if let table = block.table { TablePreview(table: table) }
                    }
                case .heading:
                    Text(block.text ?? "").font(.toile(.title2))
                case .patternCard:
                    PatternCardPreview()
                case .image:
                    RoundedRectangle(cornerRadius: DS.Radius.card)
                        .strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .frame(height: 90)
                        .overlay(Label("Image", systemImage: "photo").foregroundStyle(Color.secondary))
                default:
                    EmptyView()
                }
            }
        }
    }
}

/// A table shown read-only, for template previews.
struct TablePreview: View {
    let table: TableData

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: DS.Space.l, verticalSpacing: DS.Space.s) {
            GridRow {
                ForEach(table.columns) { Text($0.title).font(.toile(.footnote)).foregroundStyle(Color.secondary) }
            }
            Divider()
            ForEach(table.rows) { row in
                GridRow {
                    ForEach(Array(row.cells.enumerated()), id: \.offset) { _, cell in
                        Text(cell.isEmpty ? " " : cell).font(.toile(.callout))
                    }
                }
            }
        }
        .padding(DS.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
    }
}


/// A picture of the pattern card's layout for the Templates section: the boxes in
/// their places, without the fields.
struct PatternCardPreview: View {
    var body: some View {
        VStack(spacing: DS.Space.m) {
            HStack(spacing: DS.Space.l) {
                lines(["Style number", "Style name", "Description"])
                Circle().strokeBorder(.quaternary).frame(width: 60, height: 60)
                lines(["Size range", "Season", "Patternmaker"])
            }
            HStack(spacing: DS.Space.m) { box("Pieces"); box("Sketches") }
            HStack(spacing: DS.Space.m) { box("Notes", height: 70); box("Swatches", height: 70) }
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
    }

    private func lines(_ labels: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(labels, id: \.self) { label in
                Text(label).font(.toile(.caption)).foregroundStyle(Color.secondary)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .bottom) { Divider() }
            }
        }
    }

    private func box(_ title: String, height: CGFloat = 110) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.toile(.caption)).foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity).padding(.vertical, 4)
                .background(.quaternary.opacity(0.5))
            Spacer(minLength: 0)
        }
        .frame(height: height)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control))
        .overlay { RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(.quaternary) }
    }
}



/// Headlines from the source: the title the page gives itself, as Messages and Mail
/// show it, fetched with Apple's LinkPresentation.
@MainActor
enum Headlines {
    private static var tried: Set<UUID> = []

    /// Replaces a stand-in title with the page's headline. Tried once per link
    /// per launch, so a page that has none is not asked again and again.
    static func fill(_ item: ReadLaterItem) async {
        guard item.needsHeadline, let url = item.url, !tried.contains(item.id) else { return }
        tried.insert(item.id)
        // Video sites name the uploader in their page data; their own oEmbed
        // service gives the video's real title.
        if let title = await videoTitle(for: url) {
            item.title = title
            return
        }
        let provider = LPMetadataProvider()
        provider.timeout = 12
        guard let metadata = try? await provider.startFetchingMetadata(for: url),
              let title = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else { return }
        item.title = title
    }

    /// YouTube's and Vimeo's public oEmbed endpoints, which exist for exactly this:
    /// showing a link's title and author.
    private static func videoTitle(for url: URL) async -> String? {
        let host = (url.host() ?? "").lowercased()
        let endpoint: String
        if host.contains("youtube.") || host.contains("youtu.be") {
            endpoint = "https://www.youtube.com/oembed"
        } else if host.contains("vimeo.") {
            endpoint = "https://vimeo.com/api/oembed.json"
        } else {
            return nil
        }
        guard var components = URLComponents(string: endpoint) else { return nil }
        components.queryItems = [URLQueryItem(name: "url", value: url.absoluteString),
                                 URLQueryItem(name: "format", value: "json")]
        guard let request = components.url,
              let (data, response) = try? await URLSession.shared.data(from: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = (json["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else { return nil }
        return title
    }
}


#if os(iOS)
/// One section row on the home screen: tap to open it, drop something on it to
/// file it there. It highlights while a drag is over it, so you can see where the
/// item will land before letting go.
struct HomeDropRow<Label: View>: View {
    let isSelected: Bool
    let onTap: () -> Void
    let onDrop: ([String]) -> Bool
    @ViewBuilder let label: () -> Label
    @State private var targeted = false

    var body: some View {
        Button(action: onTap) {
            label()
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background {
            if targeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.accentColor.opacity(0.18))
                    .padding(3)
            }
        }
        .dropDestination(for: String.self) { payloads, _ in
            onDrop(payloads)
        } isTargeted: { targeted = $0 }
    }
}

extension View {
    /// The padding of a row in a home-screen card.
    func homeRowPadding() -> some View {
        padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
    }
}
#endif


// MARK: - Rename, the same everywhere

/// What is being renamed: the name it has now, and how to store the new one.
struct RenameRequest: Identifiable {
    let id = UUID()
    let current: String
    let apply: (String) -> Void
}

/// "Rename…" for any touch-and-hold or right-click menu. A menu closes as soon as
/// something in it is chosen, so the button only asks; the list it sits in shows
/// the box to type in (`renameAlert`).
struct RenameButton: View {
    let current: String
    let ask: (RenameRequest) -> Void
    let apply: (String) -> Void

    init(_ current: String, ask: @escaping (RenameRequest) -> Void, apply: @escaping (String) -> Void) {
        self.current = current
        self.ask = ask
        self.apply = apply
    }

    var body: some View {
        Button {
            ask(RenameRequest(current: current, apply: apply))
        } label: {
            Label("Rename\u{2026}", systemImage: "pencil")
        }
    }
}

private struct RenameAlert: ViewModifier {
    @Binding var request: RenameRequest?
    @State private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert("Rename", isPresented: Binding(get: { request != nil },
                                                  set: { if !$0 { request = nil } })) {
                TextField("Name", text: $draft)
                Button("Cancel", role: .cancel) { }
                Button("Rename") {
                    let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { request?.apply(name) }
                }
            }
            .onChange(of: request?.id) { draft = request?.current ?? "" }
    }
}

extension View {
    /// The box that a `RenameButton` in this view's menus opens.
    func renameAlert(_ request: Binding<RenameRequest?>) -> some View {
        modifier(RenameAlert(request: request))
    }
}


// MARK: - Search across everything

/// What a search finds in every part of the library at once, grouped by where each
/// thing lives, the way Notes and Mail search all folders rather than one.
/// "#tag" finds that tag, wherever things carry tags.
struct SearchEverywhereView: View {
    let search: String
    let openHandout: (Handout) -> Void
    let openReference: (ReferenceItem) -> Void
    let openTemplate: (BlockTemplate) -> Void
    var openSewing: (SewingOrder) -> Void = { _ in }

    @Query(filter: #Predicate<Handout> { $0.deletedAt == nil }, sort: \Handout.updatedAt, order: .reverse)
    private var handouts: [Handout]
    @Query(filter: #Predicate<ReadLaterItem> { $0.deletedAt == nil }, sort: \ReadLaterItem.addedAt, order: .reverse)
    private var links: [ReadLaterItem]
    @Query(filter: #Predicate<Asset> { $0.kindRaw == "video" }, sort: \Asset.addedAt, order: .reverse)
    private var videoFiles: [Asset]
    @Query(filter: #Predicate<ReferenceItem> { $0.deletedAt == nil }, sort: \ReferenceItem.addedAt, order: .reverse)
    private var references: [ReferenceItem]
    @Query(filter: #Predicate<BlockTemplate> { $0.deletedAt == nil })
    private var templates: [BlockTemplate]
    @Query(filter: #Predicate<SewingOrder> { $0.deletedAt == nil }, sort: \SewingOrder.updatedAt, order: .reverse)
    private var sewing: [SewingOrder]
    @State private var playing: UUID? = nil

    private var tag: String? { Tags.tagQuery(search) }
    private var needle: String { search.lowercased() }

    private func matches(_ text: String, tags: [String] = []) -> Bool {
        if let tag { return tags.contains(tag) }
        return text.lowercased().contains(needle)
    }

    var body: some View {
        let foundHandouts = handouts.filter { matches($0.title + " " + $0.searchIndex, tags: $0.tags) }
        let foundLinks = links.filter { matches([$0.title, $0.urlString ?? "", $0.note ?? ""].joined(separator: " ")) }
        let tutorials = foundLinks.filter { $0.place == .tutorials }
        let toRead = foundLinks.filter { $0.place == .readLater }
        let inbox = foundLinks.filter { $0.place == .inbox }
        let foundVideos = videoFiles.filter { matches($0.originalFilename + " " + ($0.transcript ?? "")) }
        let foundReferences = references.filter { matches($0.searchText, tags: $0.tags) }
        let foundTemplates = templates.filter { matches($0.name) }
        let foundSewing = sewing.filter { matches($0.searchText) }

        List {
            if !foundHandouts.isEmpty {
                Section("Handouts") {
                    ForEach(foundHandouts, id: \.id) { handout in
                        Button { openHandout(handout) } label: {
                            ListRow(handout.title.isEmpty ? "Untitled" : handout.title,
                                    subtitle: handout.inInbox ? "Inbox" : handout.project?.name) {
                                RowIcon("doc.text")
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .toileRow()
                    }
                }
            }
            if !tutorials.isEmpty || !foundVideos.isEmpty {
                Section("Tutorials") {
                    ForEach(tutorials, id: \.id) { LinkRow(item: $0, playing: $playing).toileRow() }
                    ForEach(foundVideos, id: \.id) { asset in
                        ListRow(asset.originalFilename,
                                subtitle: ByteCountFormatter.string(fromByteCount: Int64(asset.byteSize), countStyle: .file)) {
                            RowIcon("play.rectangle")
                        }
                        .toileRow()
                    }
                }
            }
            if !foundReferences.isEmpty {
                Section("References") {
                    ForEach(foundReferences, id: \.id) { item in
                        Button { openReference(item) } label: {
                            ListRow(item.title.isEmpty ? "Untitled reference" : item.title,
                                    subtitle: item.note) {
                                RowIcon("photo")
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .toileRow()
                    }
                }
            }
            if !toRead.isEmpty {
                Section("Media") {
                    ForEach(toRead, id: \.id) { LinkRow(item: $0, playing: $playing).toileRow() }
                }
            }
            if !inbox.isEmpty {
                Section("Inbox") {
                    ForEach(inbox, id: \.id) { LinkRow(item: $0, playing: $playing).toileRow() }
                }
            }
            if !foundSewing.isEmpty {
                Section("Sewing") {
                    ForEach(foundSewing, id: \.id) { garment in
                        Button { openSewing(garment) } label: {
                            ListRow(garment.name, subtitle: garment.isTemplate ? "My order" : garment.progressText) {
                                RowIcon(garment.symbol)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .toileRow()
                    }
                }
            }
            if !foundTemplates.isEmpty {
                Section("Templates") {
                    ForEach(foundTemplates, id: \.id) { template in
                        Button { openTemplate(template) } label: {
                            ListRow(template.name.isEmpty ? "Untitled template" : template.name,
                                    subtitle: template.kind.label) {
                                RowIcon(TemplateDetailView.symbol(for: template.kind))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .toileRow()
                    }
                }
            }
        }
        .overlay {
            if foundHandouts.isEmpty && foundLinks.isEmpty && foundVideos.isEmpty
                && foundReferences.isEmpty && foundTemplates.isEmpty && foundSewing.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }
}


// MARK: - Sewing

/// Garments being sewn, garments finished, and orders of your own to start from.
struct SewingListView: View {
    let search: String
    @Binding var selection: SewingOrder?
    @State private var renaming: RenameRequest?
    @Query(filter: #Predicate<SewingOrder> { $0.deletedAt == nil }, sort: \SewingOrder.updatedAt, order: .reverse)
    private var orders: [SewingOrder]

    private func matches(_ order: SewingOrder) -> Bool {
        search.isEmpty || order.searchText.lowercased().contains(search.lowercased())
    }

    var body: some View {
        let shown = orders.filter(matches)
        let sewing = shown.filter { !$0.isTemplate && $0.finishedAt == nil }
        let finished = shown.filter { !$0.isTemplate && $0.finishedAt != nil }
        let mine = shown.filter(\.isTemplate)
        List(selection: Binding(get: { selection?.id },
                                set: { id in selection = orders.first { $0.id == id } })) {
            if !sewing.isEmpty {
                Section("Sewing now") { ForEach(sewing, id: \.id) { row($0) } }
            }
            if !finished.isEmpty {
                Section("Finished") { ForEach(finished, id: \.id) { row($0) } }
            }
            if !mine.isEmpty {
                Section("My orders") { ForEach(mine, id: \.id) { row($0) } }
            }
        }
        .overlay {
            if shown.isEmpty {
                ContentUnavailableView("Nothing on the table", systemImage: "scissors",
                                       description: Text("Press + and pick a garment. Its steps come in sewing order, ready to tick off."))
            }
        }
        .renameAlert($renaming)
    }

    private func row(_ order: SewingOrder) -> some View {
        ListRow(order.name.isEmpty ? "Untitled" : order.name,
                subtitle: order.isTemplate ? "\(order.steps.count) steps" : order.progressText) {
            RowIcon(order.symbol)
        }
        .toileRow(selected: selection?.id == order.id)
        .tag(order.id)
        .contextMenu {
            RenameButton(order.name) { renaming = $0 } apply: { order.name = $0 }
            SewingOrderMenu(order: order, onSaveAsOrder: {
                order.modelContext?.insert(order.savedAsOrder(named: "My \(order.garment.lowercased())"))
            })
        }
    }
}




#if os(iOS)
/// The one place + lives, and the width of the window decides where that is.
///
/// Apple puts a toolbar along the bottom of an iPhone and along the top of an iPad
/// or a Mac. So on a narrow window + sits at the bottom right beside the search
/// field, where a thumb reaches it, the way Notes puts compose next to search; on a
/// full iPad window it pins to the trailing edge of its own column's top bar. It
/// follows the size class rather than the operating system, so an iPad in Slide
/// Over behaves like a phone. Every screen that makes something uses this, so +
/// can never drift or appear twice.
struct AddButton<Items: View>: ToolbarContent {
    /// Whether this column owns the search field. Only a narrow window places it
    /// here: a wide one keeps one search field, in the sidebar.
    let search: Bool
    let narrow: Bool
    var label: String = "New"
    @ViewBuilder let items: () -> Items

    init(search: Bool, narrow: Bool, label: String = "New",
         @ViewBuilder items: @escaping () -> Items) {
        self.search = search
        self.narrow = narrow
        self.label = label
        self.items = items
    }

    var body: some ToolbarContent {
        if narrow {
            if search {
                DefaultToolbarItem(kind: .search, placement: .bottomBar)
                // Its own glass circle beside the field, as Notes draws compose, not
                // a button tucked inside the search capsule.
                ToolbarSpacer(.fixed, placement: .bottomBar)
            } else {
                ToolbarSpacer(.flexible, placement: .bottomBar)
            }
            ToolbarItem(placement: .bottomBar) { menu }
        } else {
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
    }

    private var menu: some View {
        Menu { items() } label: {
            Label(label, systemImage: "plus")
        }
        .menuIndicator(.hidden)
        .accessibilityLabel(label)
    }
}
#endif


extension View {
    /// A search field only where this screen should own one.
    ///
    /// On a phone each screen stands alone, so the list carries its own field. On a
    /// wide iPad both columns are on screen at once and the sidebar's field already
    /// searches the whole library, so this column goes without. The Mac keeps its
    /// field in the window toolbar instead, where a Mac app puts search, so this
    /// column goes without there too.
    @ViewBuilder
    func searchableWhenNarrow(text: Binding<String>, narrow: Bool, prompt: String) -> some View {
        #if os(iOS)
        if narrow {
            searchable(text: text, prompt: prompt)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
