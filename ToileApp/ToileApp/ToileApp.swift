import SwiftUI
import SwiftData
import CloudKit
import ToileCore

@main
struct ToileApp: App {

    let container: ModelContainer
    @State private var library: LibraryStore?
    @State private var startupError: String?

    /// Why iCloud sync is off, when it is. Nil means syncing.
    /// iOS draws navigation titles ("Toile", "Handouts") itself, in the system font,
    /// so they are pointed at the app's font here, at the same sizes Apple uses.
    static func styleNavigationTitles() {
        #if os(iOS)
        guard let family = ToileFonts.currentBody.family else { return }
        func font(_ size: CGFloat) -> UIFont {
            let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
                .withSymbolicTraits(.traitBold)
            return descriptor.map { UIFont(descriptor: $0, size: size) } ?? .boldSystemFont(ofSize: size)
        }
        guard UIFont.fontNames(forFamilyName: family).count > 0 else { return }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: font(34)]
        bar.titleTextAttributes = [.font: font(17)]
        #endif
    }

    static var syncProblem: String?

    /// The iCloud container the store is mirrored to. It has to match the one in
    /// every target's entitlements; the account check asks about this one by name
    /// rather than guessing a default.
    static let cloudContainer = "iCloud.com.tatul.toile"

    /// Keeps `syncProblem` true to what iCloud is actually doing, rather than to
    /// whether the store opened.
    static func watchSync() {
        SyncMonitor.shared.onChange = { message in
            Self.syncProblem = message
            NotificationCenter.default.post(name: .toileSyncChanged, object: nil)
        }
        SyncMonitor.shared.start(containerIdentifier: Self.cloudContainer)
    }

    init() {
        // macOS only opens the app's sandbox to Apple's iCloud service when the app
        // links CloudKit itself. SwiftData uses CloudKit only indirectly, so without
        // this line sync worked when Xcode started the app and was blocked every other
        // time (CKError 6, "deny mach-lookup com.apple.cloudd"). Apple's suggested fix.
        // A real call, not a bare `_ = CKRecord.self`: that is optimized away in a
        // finished build, and CloudKit is then left unlinked again.
        _ = NSStringFromClass(CKRecord.self)
        ToileFonts.register()
        ToileFonts.adoptFiraOnce()
        Self.styleNavigationTitles()
        Self.adoptHandedOverStore()
        #if DEBUG
        // For checking layouts in the simulator: `-uiDemo` opens a throwaway library
        // (in memory, never synced) with one sample handout, already open.
        if CommandLine.arguments.contains("-uiDemo") {
            let schema = Schema(ToileSchema.models)
            container = try! ModelContainer(for: schema,
                                            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
            let context = container.mainContext
            let handout = Handout(title: "Sample handout", origin: .created)
            context.insert(handout)
            let sheet = Block(kind: .measurements, order: 0)
            sheet.sheet = MeasurementTemplates.all.first { $0.id.hasSuffix("-model") }?.sheet
                ?? MeasurementTemplates.blank.sheet
            sheet.handout = handout
            context.insert(sheet)
            let text = Block(kind: .text, order: 1)
            text.richText = AttributedString("1. Take half of front armhole and add two inches =")
            text.handout = handout
            context.insert(text)
            // `-uiDemoCard` puts the pattern card first, to check it without scrolling.
            let cardFirst = CommandLine.arguments.contains("-uiDemoCard")
            for block in PageTemplates.patternCard.makeBlocks() {
                block.order = cardFirst ? -1 : 2
                block.handout = handout
                context.insert(block)
            }
            // `-uiDemoChart` puts the measurement chart first, to check its bands.
            if CommandLine.arguments.contains("-uiDemoChart") {
                for (offset, block) in PageTemplates.maleChart.makeBlocks().enumerated() {
                    block.order = -10 + offset
                    block.handout = handout
                    context.insert(block)
                }
            }
            // `-uiDemoCollection` puts a collection plan's looks board first.
            if CommandLine.arguments.contains("-uiDemoCollection") {
                let board = Block(kind: .looks, order: -2)
                var looks = LooksBoard(emptyLooks: 4)
                looks.looks[0].stage = .toile
                looks.looks[1].stage = .sketch
                looks.looks[2].stage = .final
                looks.looks[0].notes = "Wool crepe, shorter jacket"
                board.looks = looks
                board.handout = handout
                context.insert(board)
            }
            // `-uiDemoTimeline` puts a timeline first: started three weeks ago, due in
            // six weeks, first step done and one date set by hand.
            if CommandLine.arguments.contains("-uiDemoTimeline") {
                let block = Block(kind: .timeline, order: -3)
                var plan = CollectionTimeline.standard(start: Calendar.current.date(byAdding: .day, value: -21, to: Date())!)
                plan.deadline = Calendar.current.date(byAdding: .day, value: 42, to: Date())
                plan.steps[0].done = true
                plan.steps[2].manualDate = Calendar.current.date(byAdding: .day, value: 2, to: Date())
                block.timeline = plan
                block.handout = handout
                context.insert(block)
            }
            handout.reindex()
            return
        }
        #endif
        do {
            let schema = Schema(ToileSchema.models)
            // .automatic puts the store in CloudKit, so the same library appears on
            // every device signed into the same Apple Account.
            let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
            container = try ModelContainer(for: schema, configurations: configuration)
            // Building the store succeeding proves only that the schema is legal.
            // Everything that actually stops a device syncing — not signed in,
            // iCloud off for Toile, storage full, no network — never reaches this
            // line, so the watching happens separately.
            Self.watchSync()
        } catch {
            // A library that cannot sync is still better than an app that will not
            // open — but it must say so. This fallback once hid a sync failure for
            // hours; now the sidebar shows it.
            Self.syncProblem = (error as NSError).localizedFailureReason ?? error.localizedDescription
            let schema = Schema(ToileSchema.models)
            let fallback = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            container = try! ModelContainer(for: schema, configurations: fallback)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(library: $library, startupError: $startupError)
                #if os(iOS)
                // The app background reaches the screen edges, so pulling a page past
                // its end shows the same tone, not a white band.
                .background(DS.Palette.background.ignoresSafeArea())
                #endif
                .task {
                    adoptCoursesAsTags()
                    guard library == nil else { return }
                    do {
                        let store = try LibraryStore()
                        library = store
                        // The store falls back to a local folder when iCloud Drive
                        // is not available, which keeps the app usable but means
                        // imported files never leave this device. That used to
                        // happen in silence; now it says so, because "my files are
                        // not on my iPad" looks identical to a database that is not
                        // syncing, and the two have different cures.
                        if !store.isUsingiCloud {
                            SyncMonitor.shared.reportFilesAreLocalOnly()
                        }
                    }
                    catch { startupError = error.localizedDescription }
                }
        }
        .modelContainer(container)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Files\u{2026}") { requestToileCommand(.toileImportRequested) }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
            }
            // What used to be toolbar buttons. A command is a notification rather than
            // a call, because the File menu has no idea which handout is open; the open
            // handout listens, and with nothing open nobody is listening, so the
            // command does nothing instead of doing it to the wrong thing.
            CommandGroup(after: .saveItem) {
                Button("Export as PDF\u{2026}") { requestToileCommand(.toileExportRequested) }
                    .keyboardShortcut("e", modifiers: .command)
                Button("Duplicate") { requestToileCommand(.toileDuplicateRequested) }
                    .keyboardShortcut("d", modifiers: .command)
                Divider()
                Button("Move to Trash") { requestToileCommand(.toileTrashRequested) }
                    .keyboardShortcut(.delete, modifiers: .command)
            }
            // Format menu: headings, bold, lists, indent, quote, with Notes' shortcuts.
            FormatCommands()
        }
        #if os(macOS)
        Settings {
            FontSettingsView()
        }
        #endif
    }
}

/// File-level so no menu button has to capture the app itself.
private func requestToileCommand(_ name: Notification.Name) {
    NotificationCenter.default.post(name: name, object: nil)
}

extension ToileApp {

    /// The "course or module" field became tags. Whatever was typed there is moved
    /// across once, so no handout loses what it said.
    @MainActor
    func adoptCoursesAsTags() {
        let context = container.mainContext
        let descriptor = FetchDescriptor<Handout>(predicate: #Predicate { $0.courseName != nil })
        guard let found = try? context.fetch(descriptor), !found.isEmpty else { return }
        for handout in found { handout.adoptCourseAsTag() }
        try? context.save()
    }

    /// Takes over a library handed to the app through its own iCloud container.
    ///
    /// Turning on iCloud means turning on the App Sandbox, and a sandboxed app keeps
    /// its data somewhere nothing outside can write to — not even to help it move
    /// house. So the old store is left in the app's iCloud container, which both
    /// sides can reach, and the app collects it here on the next launch. Runs once:
    /// the hand-over folder is removed as soon as it has been read.
    static func adoptHandedOverStore() {
        let fm = FileManager.default
        guard let ubiquity = fm.url(forUbiquityContainerIdentifier: nil) else { return }
        let handover = ubiquity.appendingPathComponent("Documents/Migrate", isDirectory: true)
        let source = handover.appendingPathComponent("default.store")
        guard fm.fileExists(atPath: source.path) else { return }

        guard let support = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                        appropriateFor: nil, create: true) else { return }
        for part in ["default.store", "default.store-shm", "default.store-wal"] {
            let from = handover.appendingPathComponent(part)
            let to = support.appendingPathComponent(part)
            guard fm.fileExists(atPath: from.path) else { continue }
            try? fm.removeItem(at: to)
            try? fm.copyItem(at: from, to: to)
        }
        // Gone as soon as it has been taken, so a later launch does not undo work
        // done since by writing the old library back over it.
        try? fm.removeItem(at: handover)
    }
}

extension Notification.Name {
    static let toileImportRequested = Notification.Name("toileImportRequested")
    static let toileExportRequested = Notification.Name("toileExportRequested")
    static let toileDuplicateRequested = Notification.Name("toileDuplicateRequested")
    static let toileTrashRequested = Notification.Name("toileTrashRequested")
    /// Carries a search string, such as "#draping", for the library to show.
    static let toileSearchRequested = Notification.Name("toileSearchRequested")
    /// Carries what to add from the bottom bar: a block kind's raw value, or
    /// "measurements:<template id>", "image", "pasteImage".
    static let toileAddBlockRequested = Notification.Name("toileAddBlockRequested")
    /// iCloud started or stopped carrying the library. Sent so a view showing
    /// `ToileApp.syncProblem` can redraw when the answer changes after launch.
    static let toileSyncChanged = Notification.Name("toileSyncChanged")
}

struct RootView: View {
    @Binding var library: LibraryStore?
    @Binding var startupError: String?
    /// Read here so changing the font in Settings redraws the whole window.
    @AppStorage(ToileFonts.bodyFontKey) private var bodyFont = ToileFonts.defaultBodyFont
    @AppStorage(ToileFonts.titleFontKey) private var titleFont = "sans"

    var body: some View {
        Group {
            if let library {
                LibraryView(library: library)
            } else if let startupError {
                ContentUnavailableView("Library unavailable", systemImage: "exclamationmark.icloud",
                                       description: Text(startupError))
            } else {
                ProgressView("Opening your library…")
            }
        }
        .font(.toile(.body))
        // Every view asks for its font as it draws, so a new identity makes them
        // all ask again. It also closes the open handout, which is the price.
        .id(bodyFont + titleFont)
    }
}

/// Toile ▸ Settings (⌘,). Each font is shown in itself, with a sample of what a
/// handout looks like in it.
struct FontSettingsView: View {
    @AppStorage(ToileFonts.bodyFontKey) private var bodyFont = ToileFonts.defaultBodyFont
    @AppStorage(ToileFonts.titleFontKey) private var titleFont = "sans"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
        Picker("Titles", selection: $titleFont) {
            Text("Same as text").tag("sans")
            Text("Fraunces").tag("fraunces")
        }
        .pickerStyle(.segmented)
        .frame(width: 300)
        HStack(alignment: .top, spacing: 20) {
            List(ToileFonts.bodyChoices, selection: Binding(
                get: { Optional(bodyFont) },
                set: { if let id = $0 { bodyFont = id } }
            )) { choice in
                Text(choice.name)
                    .font(choice.family.map { .custom($0, size: 14) } ?? .system(size: 14))
                    .tag(choice.id)
            }
            .frame(width: 190)

            preview
        }
        }
        .padding(20)
        .frame(width: 600, height: 380)
    }

    private var preview: some View {
        let choice = ToileFonts.bodyChoices.first { $0.id == bodyFont } ?? ToileFonts.bodyChoices[0]
        let face: (CGFloat) -> Font = { size in
            choice.family.map { .custom($0, size: size) } ?? .system(size: size)
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Two part sleeve")
                .font(titleFont == "fraunces" ? .custom(ToileFonts.heading, size: 22) : face(21).bold())
            Text("Measure the armhole before drafting the cap. Ease is added to the cap, not the armhole.")
                .font(face(12.5))
            Text("Bold for emphasis, and italic for a term.")
                .font(face(12.5)).bold()
            Divider()
            ForEach([("Front armhole", "10 ¼ in"), ("Back armhole", "10 ⅜ in"), ("Sleeve cap height", "6 ⅞\"")],
                    id: \.0) { row in
                HStack {
                    Text(row.0)
                    Spacer()
                    Text(row.1).monospacedDigit()
                }
                .font(face(12.5))
            }
            if !choice.hasTabularFigures {
                Text("\(choice.name) has no tabular figures, so numbers in measurement columns won't line up as neatly.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
