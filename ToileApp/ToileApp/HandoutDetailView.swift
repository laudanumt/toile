import SwiftUI
import SwiftData
import AVKit
import Combine
import WebKit
import ToileCore
import UniformTypeIdentifiers

/// Which field has the keyboard. Blocks and their captions are separate targets so
/// Return can walk from one to the next in reading order.
enum FieldFocus: Hashable {
    case title
    case block(UUID)
    case caption(UUID)
}

struct HandoutDetailView: View {
    @Bindable var handout: Handout
    let library: LibraryStore

    @Environment(\.modelContext) private var context
    @State private var exportResult: String?
    @State private var pdfToSave: PDFFile?
    @State private var focusedBlockID: UUID?
    @State private var pickingImage = false
    @State private var insertAfter: Block?
    /// An empty image block waiting for its picture, when the picker was opened from it.
    @State private var fillingImageBlock: Block?
    @FocusState private var focus: FieldFocus?
    @Query(sort: \Project.order) private var projects: [Project]
    @Query(filter: #Predicate<Handout> { $0.deletedAt == nil }) private var allHandouts: [Handout]
    @Query(filter: #Predicate<BlockTemplate> { $0.deletedAt == nil }, sort: \BlockTemplate.name)
    private var templates: [BlockTemplate]
    /// The block being saved as a template, and the name being typed for it.
    @State private var savingTemplateOf: Block?
    @State private var templateName = ""

    var body: some View {
        if handout.deletedAt != nil {
            // Editing something you have deleted only risks losing the edit when the
            // Trash is emptied, so the page waits until it is put back.
            ContentUnavailableView("In the Trash", systemImage: "trash",
                                   description: Text("Put it back to edit it."))
        } else {
            editor
        }
    }

    private var editor: some View {
        PageColumn {
                header
                Divider()

                if handout.orderedBlocks.isEmpty {
                    emptyState
                } else {
                    ForEach(handout.orderedBlocks, id: \.id) { block in
                        row(for: block)
                    }
                }

        }
        .fileImporter(isPresented: $pickingImage,
                      allowedContentTypes: [.image],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                if let target = fillingImageBlock, let first = urls.first {
                    fillImage(target, from: first)
                    for url in urls.dropFirst() { insertImage(from: url, after: target) }
                } else {
                    for url in urls { insertImage(from: url, after: insertAfter) }
                }
            }
            fillingImageBlock = nil
        }
        .dropDestination(for: URL.self) { urls, _ in
            // Dragging a picture straight onto the page is the quickest way in.
            for url in urls { insertImage(from: url, after: handout.orderedBlocks.last) }
            return !urls.isEmpty
        }
        // Export and Move to Trash left the toolbar for the File menu and the
        // right-click menu. These are how a menu command reaches the open handout.
        .onReceive(NotificationCenter.default.publisher(for: .toileExportRequested)) { _ in export() }
        .onReceive(NotificationCenter.default.publisher(for: .toileDuplicateRequested)) { _ in duplicateHandout() }
        .onReceive(NotificationCenter.default.publisher(for: .toileTrashRequested)) { _ in handout.moveToTrash() }
        .onReceive(NotificationCenter.default.publisher(for: .toileAddBlockRequested)) { note in
            if let request = note.object as? String { addFromBottomBar(request) }
        }
        .alert("Save as template", isPresented: Binding(
            get: { savingTemplateOf != nil },
            set: { if !$0 { savingTemplateOf = nil } }
        )) {
            TextField("Name", text: $templateName)
            if let block = savingTemplateOf, BlockTemplate.hasNumbers(block) {
                // A filled-in sheet: usually you want the form, not this client's numbers.
                Button("Save without my numbers") { saveTemplate(clearingNumbers: true) }
                Button("Save with my numbers") { saveTemplate(clearingNumbers: false) }
            } else {
                Button("Save") { saveTemplate(clearingNumbers: false) }
            }
            Button("Cancel", role: .cancel) { savingTemplateOf = nil }
        } message: {
            Text("It will appear under Templates, and in + in the bottom bar.")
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
    private func row(for block: Block) -> some View {
        let blocks = handout.orderedBlocks
        BlockRow(block: block,
                 sharedSheets: sharedSheets,
                 calc: pageCalc,
                 handout: handout,
                 library: library,
                 isFirst: block.id == blocks.first?.id,
                 isLast: block.id == blocks.last?.id,
                 onEdit: { handout.reindex() },
                 onMove: { move(block, by: $0) },
                 onDuplicate: { duplicate(block) },
                 onDelete: { delete(block) },
                 onInsertBelow: { add($0, after: block) },
                 templates: templates,
                 onInsertTemplate: { insert($0, after: block) },
                 onSaveTemplate: {
                     templateName = BlockTemplate.suggestedName(for: block)
                     savingTemplateOf = block
                 },
                 onCopy: { BlockClipboard.copy([block]) },
                 onPasteBelow: { pasteBlocks(after: block) },
                 onInsertImage: { beginImagePick(after: block) },
                 onPickImages: { urls in
                     guard let first = urls.first else { return }
                     fillImage(block, from: first)
                     for url in urls.dropFirst() { insertImage(from: url, after: block) }
                 },
                 onDropImage: { fillImage(block, from: $0) },
                 onConvert: { convert(block, to: $0) },
                 focus: $focus,
                 onSubmitField: { advance(from: block) })
    }

    /// Works out lines like "half of back armhole and add two inches =" from the
    /// measurement blocks on this page and the sheets the project shares.
    private var pageCalc: PlainCalc {
        PlainCalc.forPage(sheets: handout.orderedBlocks.compactMap { $0.kind == .measurements ? $0.sheet : nil },
                          external: MeasurementSheet.externalValues(from: sharedSheets))
    }

    /// Measurement sheets published by other handouts in this project. A handout only
    /// ever sees its own project's sheets, so two courses cannot borrow each other's
    /// numbers by accident.
    private var sharedSheets: [MeasurementSheet.Shared] {
        guard let project = handout.project else { return [] }
        let siblings = allHandouts.filter { $0.project?.id == project.id && $0.id != handout.id }
        return siblings.flatMap { sibling -> [MeasurementSheet.Shared] in
            sibling.orderedBlocks.compactMap { block -> MeasurementSheet.Shared? in
                guard let name = block.sharedName, let sheet = block.sheet else { return nil }
                return MeasurementSheet.Shared(name: name, sheet: sheet)
            }
        }
    }

    // MARK: header

    private var header: some View {
        // Title, then one row of soft chips: project, tags, and a dashed "+ tag".
        // Nothing looks like a form until you touch it.
        VStack(alignment: .leading, spacing: DS.Space.m) {
            PageTitleField(text: $handout.title)
                .focused($focus, equals: .title)
                .onSubmit { focusFirstBlock() }
                .onChange(of: handout.title) { _, _ in handout.reindex() }

            FlowLayout(spacing: DS.Space.s) {
                projectChip
                ForEach(handout.tags, id: \.self) { tag in
                    TagChip(tag: tag) { handout.removeTag(tag) }
                }
                AddTagChip(tags: $handout.tags,
                           suggestions: Tags.inUse(allHandouts.map(\.tags)),
                           onChange: { handout.reindex() })
            }
        }
        .padding(.bottom, 4)
        // Right-clicking the top of the page offers what right-clicking the handout
        // in the list offers.
        .contextMenu { documentActions }
    }

    private var projectChip: some View {
        Menu {
            Button("No project", systemImage: "folder.badge.minus") { handout.project = nil }
            Divider()
            ForEach(projects, id: \.id) { project in
                Button { handout.project = project } label: {
                    ToileIconLabel(project.name, icon: project.symbol)
                }
            }
        } label: {
            ToileIconLabel(handout.project?.name ?? "No project",
                           icon: handout.project?.symbol ?? "folder")
                .chip(tinted: false, muted: handout.project == nil)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("File this handout in a project")
    }

    /// Everything you can do to a whole handout, in one place so the page and the
    /// list cannot drift apart.
    @ViewBuilder
    private var documentActions: some View {
        Button("Duplicate", systemImage: "plus.square.on.square") { duplicateHandout() }
        Button("Export as PDF\u{2026}", systemImage: "square.and.arrow.up") { export() }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) { handout.moveToTrash() }
    }

    /// A faint first line rather than a message: clicking it is where you start.
    private var emptyState: some View {
        Button { addFromBottomBar("text") } label: {
            Text("Start writing, or press + below")
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 6)
    }

    // MARK: editing

    /// Writes a new order back onto the blocks, keeping the numbers gapless.
    private func apply(_ ids: [UUID]) {
        let positions = BlockOrdering.positions(for: ids)
        for block in handout.orderedBlocks {
            if let index = positions[block.id] { block.order = index }
        }
        handout.reindex()
    }

    private func move(_ block: Block, by delta: Int) {
        apply(BlockOrdering.move(handout.orderedBlocks.map(\.id), id: block.id, by: delta))
    }

    /// The bottom bar adds at the end of the page, where you are writing.
    private func addFromBottomBar(_ request: String) {
        let last = handout.orderedBlocks.last
        switch request {
        case "image": beginImagePick(after: last)
        case "pasteImage": pasteImage(after: last)
        case "pasteBlock": pasteBlocks(after: last)
        default:
            if request.hasPrefix("template:"),
               let id = UUID(uuidString: String(request.dropFirst("template:".count))),
               let template = templates.first(where: { $0.id == id }) {
                insert(template, after: last)
            } else if request.hasPrefix("measurements:") {
                let id = String(request.dropFirst("measurements:".count))
                add(.measurements, after: last, template: MeasurementTemplates.all.first { $0.id == id })
            } else if let kind = BlockKind(rawValue: request) {
                add(kind, after: last)
            }
        }
    }

    /// A fresh copy of a saved template, placed after a block (or at the top).
    /// Blocks copied from this page or another one, pasted as fresh copies.
    private func pasteBlocks(after sibling: Block?) {
        guard let clip = BlockClipboard.read() else { return }
        var anchor = sibling
        for new in clip.makeBlocks() {
            new.handout = handout
            context.insert(new)
            apply(BlockOrdering.insert(handout.orderedBlocks.map(\.id).filter { $0 != new.id },
                                       newID: new.id, after: anchor?.id))
            anchor = new
        }
        handout.reindex()
    }

    private func insert(_ template: BlockTemplate, after sibling: Block?) {
        let new = template.makeBlock(order: 0)
        new.handout = handout
        context.insert(new)
        apply(BlockOrdering.insert(handout.orderedBlocks.map(\.id).filter { $0 != new.id },
                                   newID: new.id, after: sibling?.id))
        handout.reindex()
    }

    private func saveTemplate(clearingNumbers: Bool) {
        guard let block = savingTemplateOf else { return }
        let name = templateName.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(BlockTemplate(name: name.isEmpty ? BlockTemplate.suggestedName(for: block) : name,
                                     from: block, clearingNumbers: clearingNumbers))
        try? context.save()
        savingTemplateOf = nil
    }

    private func add(_ kind: BlockKind, after sibling: Block?, template: MeasurementTemplate? = nil) {
        let new = Block(kind: kind, order: 0)
        if kind == .measurements {
            new.sheet = (template ?? MeasurementTemplates.blank).sheet
        }
        if kind == .table {
            new.table = TableData(columns: [.init("Item"), .init("Amount", numeric: true)], emptyRows: 3)
        }
        if kind == .looks {
            new.looks = LooksBoard(emptyLooks: 6)
        }
        if kind == .timeline {
            new.timeline = .standard()
        }
        new.handout = handout
        context.insert(new)
        apply(BlockOrdering.insert(handout.orderedBlocks.map(\.id).filter { $0 != new.id },
                                   newID: new.id, after: sibling?.id))
        focusedBlockID = new.id
    }

    /// Return moves to the next place you can type. If there is nothing after this
    /// block, a text block is made — so the end of a document is never a dead end.
    private func advance(from block: Block) {
        let blocks = handout.orderedBlocks
        guard let index = blocks.firstIndex(where: { $0.id == block.id }) else { return }

        if let next = blocks[(index + 1)...].first(where: { $0.kind != .divider }) {
            focus = (next.kind == .image || next.kind == .video || next.kind == .attachment)
                ? .caption(next.id)
                : .block(next.id)
            return
        }
        let new = Block(kind: .text, order: 0)
        new.handout = handout
        context.insert(new)
        apply(BlockOrdering.insert(blocks.map(\.id), newID: new.id, after: block.id))
        focus = .block(new.id)
    }

    private func focusFirstBlock() {
        guard let first = handout.orderedBlocks.first else { return }
        focus = first.kind == .image ? .caption(first.id) : .block(first.id)
    }

    private func beginImagePick(after sibling: Block?) {
        insertAfter = sibling
        pickingImage = true
    }

    /// Brings a picture into the library and puts a block for it in the handout.
    /// The file is copied into Originals like any other import, so deleting the one
    /// you dragged from leaves the handout intact.
    private func insertImage(from url: URL, after sibling: Block?) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let imported = try library.importFile(at: url)
            let asset = Asset(relativePath: imported.relativePath,
                              originalFilename: imported.originalFilename,
                              kind: .image,
                              contentType: imported.contentType,
                              byteSize: imported.byteSize)
            context.insert(asset)
            attachImageBlock(assetID: asset.id, after: sibling)
        } catch {
            exportResult = "Could not add that image: \(error.localizedDescription)"
        }
    }

    /// Puts a picture into an image block that is still empty, such as Sketches on a
    /// pattern card.
    private func fillImage(_ block: Block, from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let imported = try library.importFile(at: url)
            let asset = Asset(relativePath: imported.relativePath,
                              originalFilename: imported.originalFilename,
                              kind: .image,
                              contentType: imported.contentType,
                              byteSize: imported.byteSize)
            context.insert(asset)
            block.assetID = asset.id
            handout.reindex()
        } catch {
            exportResult = "Could not add that image: \(error.localizedDescription)"
        }
    }

    private func pasteImage(after sibling: Block?) {
        guard let data = Pasteboard.imageData() else { return }
        let name = "Media/pasted-\(UUID().uuidString).png"
        do {
            let url = try library.write(data, toRelativePath: name)
            let asset = Asset(relativePath: name,
                              originalFilename: url.lastPathComponent,
                              kind: .image,
                              byteSize: data.count)
            context.insert(asset)
            attachImageBlock(assetID: asset.id, after: sibling)
        } catch {
            exportResult = "Could not paste that image: \(error.localizedDescription)"
        }
    }

    private func attachImageBlock(assetID: UUID, after sibling: Block?) {
        let new = Block(kind: .image, order: 0)
        new.assetID = assetID
        new.handout = handout
        context.insert(new)
        apply(BlockOrdering.insert(handout.orderedBlocks.map(\.id).filter { $0 != new.id },
                                   newID: new.id, after: sibling?.id))
    }

    /// The same copy that copy-and-paste makes, so every field comes along —
    /// listing them by hand is how a block once lost its formatting when duplicated.
    private func duplicate(_ block: Block) {
        guard let copy = BlockClip(blocks: [block]).makeBlocks().first else { return }
        copy.handout = handout
        context.insert(copy)
        apply(BlockOrdering.insert(handout.orderedBlocks.map(\.id).filter { $0 != copy.id },
                                   newID: copy.id, after: block.id))
    }

    private func delete(_ block: Block) {
        let remaining = BlockOrdering.remove(handout.orderedBlocks.map(\.id), id: block.id)
        context.delete(block)
        apply(remaining)
    }

    private func convert(_ block: Block, to kind: BlockKind) {
        block.kind = kind
        if kind == .measurements && block.sheet == nil {
            block.sheet = MeasurementTemplates.blank.sheet
        }
        handout.reindex()
    }

    private func duplicateHandout() {
        HandoutActions.duplicate(handout, in: context)
    }

    /// Export opens the standard Save dialog (the Files picker on iPhone), so you
    /// choose where the PDF goes. It starts in the folder you used last time.
    private func export() {
        switch HandoutExport.pdfFile(for: handout, library: library, context: context) {
        case .success(let file): pdfToSave = file
        case .failure(let error): exportResult = "Export failed: \(error.localizedDescription)"
        }
    }
}

/// Whole-handout actions wanted by more than one view.
enum HandoutActions {

    /// Copies a handout and its blocks. Returns the copy, already inserted.
    @discardableResult
    static func duplicate(_ handout: Handout, in context: ModelContext) -> Handout {
        let copy = Handout(title: handout.title + " copy", origin: handout.origin,
                           courseName: handout.courseName)
        copy.tags = handout.tags
        copy.sourceAssetID = handout.sourceAssetID
        // A copy stays in the project you made it from.
        copy.project = handout.project
        context.insert(copy)
        // The clipboard copy carries every field, and leaves out sharedName on
        // purpose: two blocks publishing one name to a project would be ambiguous.
        for b in BlockClip(blocks: handout.orderedBlocks).makeBlocks() {
            b.handout = copy
            context.insert(b)
        }
        copy.reindex()
        return copy
    }
}

/// Turning a handout into a PDF. It sits outside the view because three places ask
/// for it: the File menu, the right-click menu in the list, and the page itself.
enum HandoutExport {

    /// The finished PDF, ready for the Save dialog, named after the handout.
    static func pdfFile(for handout: Handout, library: LibraryStore,
                        context: ModelContext) -> Result<PDFFile, Error> {
        var elements: [PDFElement] = []
        if !handout.tags.isEmpty {
            elements.append(.paragraph(handout.tags.map { "#\($0)" }.joined(separator: "  ")))
        }

        for block in handout.orderedBlocks {
            elements.append(contentsOf: pdfElements(for: block, library: library, context: context))
        }

        var options = HandoutPDFExporter.Options()
        options.footerText = handout.title
        do {
            let data = try HandoutPDFExporter.makePDF(title: handout.title, elements: elements, options: options)
            let name = LibraryStore.sanitize(handout.title.isEmpty ? "Handout" : handout.title)
            return .success(PDFFile(data: data, name: name))
        } catch {
            return .failure(error)
        }
    }

    private static func pdfElements(for block: Block, library: LibraryStore,
                                    context: ModelContext) -> [PDFElement] {
        switch block.kind {
        // richText, not text: the attributed form carries bold, italic and underline
        // through to the PDF. It falls back to plain text when nothing is styled.
        case .heading:    return [.subheading(block.richText)]
        case .text:       return [.paragraph(block.richText)]
        case .divider:    return [.spacer(12)]
        case .table:
            guard let table = block.table else { return [] }
            // The PDF table has a label and a value column; further columns join the
            // value, so a three-column pieces table reads "2  ·  1½ yd".
            var rows = table.rows
                .filter { $0.isHeading ? !($0.cells.first ?? "").isEmpty : $0.cells.contains { !$0.isEmpty } }
                .map { row in
                    PDFTableRow(label: row.cells.first ?? "",
                                value: row.isHeading ? "" : row.cells.dropFirst()
                                    .filter { !$0.isEmpty }.joined(separator: "  ·  "),
                                isHeading: row.isHeading)
                }
            if table.showsTotal {
                rows.append(PDFTableRow(label: "Total",
                                        value: table.columns.indices.dropFirst().map { table.totalText(ofColumn: $0) }
                                            .filter { !$0.isEmpty }.joined(separator: "  ·  ")))
            }
            return [.table(title: block.caption, rows: rows)]
        case .patternCard:
            guard let card = block.card else { return [] }
            func data(_ id: UUID) -> Data? {
                guard let asset = try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
                else { return nil }
                return try? Data(contentsOf: library.url(forRelativePath: asset.relativePath))
            }
            func pictures(_ ids: [UUID]) -> [PatternCardPDF.Picture] {
                ids.compactMap { id in
                    data(id).map { PatternCardPDF.Picture(data: $0, placement: card.placements?[id.uuidString]) }
                }
            }
            #if DEBUG
            DemoLog.write("export: sketches=\(card.sketches.count) drawn=\(pictures(card.sketches).count)")
            #endif
            // Drawn as the printed card, the same layout as on screen.
            return [.patternCard(PatternCardPDF(card: card,
                                                flatSketch: card.flatSketch.flatMap(data),
                                                sketches: pictures(card.sketches),
                                                swatches: pictures(card.swatches)))]
        case .looks:
            // Printed as a list: each look's name, stage and notes. The pictures
            // stay on screen; a grid of photos is more than this exporter draws.
            guard let board = block.looks, !board.looks.isEmpty else { return [] }
            let rows = board.looks.map { look in
                PDFTableRow(label: look.name, value: look.stage.title,
                            note: look.notes.isEmpty ? nil : look.notes)
            }
            return [.table(title: "Looks \u{2014} \(board.summary)", rows: rows)]
        case .timeline:
            guard let plan = block.timeline, !plan.steps.isEmpty else { return [] }
            let dates = plan.dueDates()
            let rows = plan.steps.map { step in
                PDFTableRow(label: step.title,
                            value: dates[step.id].map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "\u{2014}",
                            note: plan.status(of: step))
            }
            let title = plan.deadline.map {
                "Timeline \u{2014} deadline \($0.formatted(date: .abbreviated, time: .omitted))"
            } ?? "Timeline"
            return [.table(title: title, rows: rows)]
        case .sewing:
            guard let id = block.sewingID,
                  let order = try? context.fetch(FetchDescriptor<SewingOrder>(predicate: #Predicate { $0.id == id })).first
            else { return [] }
            // Printed as a checklist: a box per step, ticked where it is done.
            let rows = order.steps.enumerated().map { index, step in
                PDFTableRow(label: "\(step.done ? "\u{2611}" : "\u{2610}")  \(index + 1). \(step.title)",
                            note: step.note)
            }
            return [.table(title: "\(order.name) \u{2014} \(order.progressText)", rows: rows)]
        case .link:
            let title = block.caption ?? block.urlString ?? ""
            return [.paragraph("\(title)\n\(block.urlString ?? "")")]
        case .measurements:
            guard let sheet = block.sheet else { return [] }
            let solution = sheet.solve()
            let rows = sheet.rows.map { row in
                PDFTableRow(label: row.label,
                            value: sheet.displayText(for: row.key, in: solution),
                            note: row.formula)
            }
            return [.table(title: "Measurements (\(sheet.displayUnit.shortName))", rows: rows)]
        case .image:
            var out: [PDFElement] = []
            if let asset = asset(for: block, context: context),
               let data = try? Data(contentsOf: library.url(forRelativePath: asset.relativePath)) {
                out.append(.image(data))
            }
            if let caption = block.caption { out.append(.paragraph(caption)) }
            return out
        case .video, .attachment:
            guard let asset = asset(for: block, context: context) else { return [] }
            return [.paragraph("Attachment: \(asset.originalFilename)")]
        }
    }

    private static func asset(for block: Block, context: ModelContext) -> Asset? {
        guard let id = block.assetID else { return nil }
        return try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
    }
}

// MARK: - one block, with its controls

struct BlockRow: View {
    @Bindable var block: Block
    let sharedSheets: [MeasurementSheet.Shared]
    var calc: PlainCalc? = nil
    let handout: Handout
    let library: LibraryStore
    let isFirst: Bool
    let isLast: Bool
    let onEdit: () -> Void
    let onMove: (Int) -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void
    let onInsertBelow: (BlockKind) -> Void
    var templates: [BlockTemplate] = []
    var onInsertTemplate: (BlockTemplate) -> Void = { _ in }
    var onSaveTemplate: () -> Void = {}
    var onCopy: () -> Void = {}
    var onPasteBelow: () -> Void = {}
    let onInsertImage: () -> Void
    var onPickImages: ([URL]) -> Void = { _ in }
    var onDropImage: (URL) -> Void = { _ in }
    let onConvert: (BlockKind) -> Void
    @FocusState.Binding var focus: FieldFocus?
    let onSubmitField: () -> Void

    @Environment(\.modelContext) private var context
    @State private var hovering = false

    /// The ⋯ waits for the pointer on the Mac, so a page of text stays quiet. A touch
    /// screen has no pointer to hover with, so there it is always shown (dimmed):
    /// otherwise Move up and Move down could never be reached on iPhone or iPad.
    private var controlsShown: Bool {
        #if os(iOS)
        true
        #else
        hovering
        #endif
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            // Each block carries its own ⋯ in its top-right corner. A measurement block
            // already has a row of controls there, so its ⋯ is part of that row.
            .overlay(alignment: .topTrailing) {
                // These carry their own ⋯ inside their header.
                if ![.measurements, .table, .patternCard, .sewing, .looks, .timeline].contains(block.kind) {
                    controls
                        .padding(block.kind == .text ? DS.Space.s : 0)
                        .opacity(controlsShown ? 1 : 0)
                }
            }
            .padding(.vertical, 4)
            .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var content: some View {
        switch block.kind {
        case .heading:
            TextField("Heading", text: textBinding)
                .font(.toile(.title2))
                .textFieldStyle(.plain)
                .focused($focus, equals: .block(block.id))
                .onSubmit { onSubmitField() }
                .onChange(of: block.text) { _, _ in onEdit() }

        case .text:
            RichTextBlockEditor(block: block, calc: calc, onEdit: onEdit)
                .focused($focus, equals: .block(block.id))

        case .link:
            LinkCardView(block: block, onEdit: onEdit)

        case .measurements:
            MeasurementBlockView(block: block, sharedSheets: sharedSheets,
                                 blockMenu: AnyView(menuItems))

        case .image:
            VStack(alignment: .leading, spacing: 6) {
                if let asset = asset {
                    FileImageView(url: library.url(forRelativePath: asset.relativePath))
                } else {
                    // An image block made by a template starts empty: a place to put
                    // a sketch or swatch, by clicking or by dropping a picture on it.
                    AddPictureMenu(multiple: true, onPick: onPickImages) {
                        RoundedRectangle(cornerRadius: DS.Radius.card)
                            .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                            .frame(height: 160)
                            .overlay {
                                VStack(spacing: DS.Space.s) {
                                    Image(systemName: "photo.badge.plus").font(.system(size: 24))
                                    Text("Add an image, or drop one here")
                                }
                                .foregroundStyle(Color.secondary)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .dropDestination(for: URL.self) { urls, _ in
                        guard let first = urls.first else { return false }
                        onDropImage(first)
                        return true
                    }
                }
                captionField
            }

        case .video:
            VStack(alignment: .leading, spacing: 6) {
                if let asset = asset { VideoBlockView(asset: asset, library: library) }
                captionField
            }

        case .attachment:
            if let asset = asset { AttachmentCardView(asset: asset, library: library) }

        case .divider:
            Divider().padding(.vertical, 6)

        case .table:
            TableBlockView(block: block, blockMenu: AnyView(menuItems), onEdit: onEdit)

        case .patternCard:
            PatternCardBlockView(block: block, library: library, blockMenu: AnyView(menuItems), onEdit: onEdit)

        case .sewing:
            SewingBlockView(block: block, blockMenu: AnyView(menuItems), onEdit: onEdit)

        case .looks:
            LooksBoardView(block: block, library: library, blockMenu: AnyView(menuItems), onEdit: onEdit)

        case .timeline:
            TimelineBlockView(block: block, blockMenu: AnyView(menuItems), onEdit: onEdit)
        }
    }

    private var controls: some View {
        Menu { menuItems } label: {
            Image(systemName: "ellipsis")
                // The dots alone are short; this gives the button the height of the
                // controls beside it.
                .frame(width: 18, height: 18)
                #if os(iOS)
                // A finger needs Apple's 44-point target, and dimmed dots keep the
                // always-shown ⋯ from shouting over the writing.
                .foregroundStyle(Color.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                #endif
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
    }

    @ViewBuilder
    private var menuItems: some View {
            Button("Move up", systemImage: "arrow.up") { onMove(-1) }.disabled(isFirst)
            Button("Move down", systemImage: "arrow.down") { onMove(1) }.disabled(isLast)
            Divider()
            Menu("Insert below", systemImage: "plus.rectangle.on.rectangle") {
                Button("Heading", systemImage: "textformat.size") { onInsertBelow(.heading) }
                Button("Text", systemImage: "text.alignleft") { onInsertBelow(.text) }
                Button("Measurements", systemImage: "ruler") { onInsertBelow(.measurements) }
                Button("Link", systemImage: "link") { onInsertBelow(.link) }
                Button("Sewing Order", systemImage: "scissors") { onInsertBelow(.sewing) }
                Button("Looks Board", systemImage: "square.grid.2x2") { onInsertBelow(.looks) }
                Button("Timeline", systemImage: "calendar") { onInsertBelow(.timeline) }
                Button("Image from a file\u{2026}", systemImage: "photo") { onInsertImage() }
                Button("Divider", systemImage: "minus") { onInsertBelow(.divider) }
                if !templates.isEmpty {
                    Divider()
                    Section("My templates") {
                        ForEach(templates, id: \.id) { template in
                            Button(template.name, systemImage: "square.on.square") { onInsertTemplate(template) }
                        }
                    }
                }
            }
            if block.kind == .heading || block.kind == .text {
                Button(block.kind == .heading ? "Turn into text" : "Turn into heading",
                       systemImage: block.kind == .heading ? "text.alignleft" : "textformat.size") {
                    onConvert(block.kind == .heading ? .text : .heading)
                }
            }
            Button("Duplicate", systemImage: "plus.square.on.square") { onDuplicate() }
            Button("Copy Block", systemImage: "doc.on.doc") { onCopy() }
            Button("Paste Block Below", systemImage: "clipboard") { onPasteBelow() }
            Button("Save as Template\u{2026}", systemImage: "square.and.arrow.down") { onSaveTemplate() }
            Divider()
            Button("Delete block", systemImage: "trash", role: .destructive) { onDelete() }
    }

    private var textBinding: Binding<String> {
        Binding(get: { block.text ?? "" }, set: { block.text = $0 })
    }

    private var captionField: some View {
        TextField("Caption", text: Binding(
            get: { block.caption ?? "" },
            set: { block.caption = $0.isEmpty ? nil : $0 }
        ))
        .textFieldStyle(.plain)
        .font(.toile(.caption))
        .foregroundStyle(.secondary)
        .focused($focus, equals: .caption(block.id))
        .onSubmit { onSubmitField() }
        .onChange(of: block.caption) { _, _ in onEdit() }
    }

    private var asset: Asset? {
        guard let id = block.assetID else { return nil }
        return try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
    }
}

// MARK: - a link, shown as something you can open

struct LinkCardView: View {
    @Bindable var block: Block
    let onEdit: () -> Void

    @State private var playing = false

    private var embed: URL? {
        block.url.flatMap { LinkDetection.embedURL(for: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if playing, let embed {
                EmbeddedVideoView(url: embed)
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.toile(.title3))
                VStack(alignment: .leading, spacing: 2) {
                    TextField("Title", text: Binding(
                        get: { block.caption ?? "" },
                        set: { block.caption = $0.isEmpty ? nil : $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.toile(.headline))
                    .onChange(of: block.caption) { _, _ in onEdit() }

                    TextField("https://…", text: Binding(
                        get: { block.urlString ?? "" },
                        set: { block.urlString = $0.isEmpty ? nil : $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.toile(.caption))
                    .foregroundStyle(.secondary)
                    .onChange(of: block.urlString) { _, _ in onEdit() }
                }
                Spacer()
                if embed != nil {
                    Button {
                        playing.toggle()
                    } label: {
                        Label(playing ? "Hide" : "Watch here",
                              systemImage: playing ? "chevron.up" : "play.circle")
                    }
                }
                if let url = block.url {
                    Link(destination: url) {
                        Label("Open", systemImage: "arrow.up.right.square")
                    }
                    .help("Open in your browser instead")
                }
            }
        }
        .padding(12)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: 8))
    }

    private var symbol: String {
        guard let url = block.url else { return "link" }
        return LinkDetection.looksLikeVideo(url) ? "play.rectangle" : "link"
    }
}

// MARK: - supporting views

struct FileImageView: View {
    let url: URL
    @State private var data: Data?

    var body: some View {
        Group {
            if let data, let image = PlatformImage(data: data) {
                Image(platformImage: image).resizable().scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                    .frame(height: 140)
                    .overlay { ProgressView() }
            }
        }
        .task { data = try? Data(contentsOf: url) }
    }
}

struct VideoBlockView: View {
    let asset: Asset
    let library: LibraryStore

    @State private var player: AVPlayer?
    @State private var status = ""

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player).frame(height: 320)
            } else {
                RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                    .frame(height: 200)
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "icloud.and.arrow.down").font(.toile(.title))
                            Text(status.isEmpty ? "Not downloaded yet" : status).font(.toile(.caption))
                            Button("Load") { Task { await load() } }
                        }
                    }
            }
        }
        .task { if library.isDownloaded(asset.relativePath) { await load() } }
    }

    private func load() async {
        status = "Downloading…"
        do {
            try await library.ensureDownloaded(asset.relativePath)
            player = AVPlayer(url: library.url(forRelativePath: asset.relativePath))
            status = ""
        } catch { status = error.localizedDescription }
    }
}

struct AttachmentCardView: View {
    let asset: Asset
    let library: LibraryStore
    @State private var shownPDF: PDFToShow?

    var body: some View {
        // The whole card opens the file, as a file does in Files or Mail; there is
        // no separate Open word to aim for. The block's ⋯ keeps its corner free.
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.toile(.title2))
                VStack(alignment: .leading) {
                    Text(asset.originalFilename)
                        .foregroundStyle(Color.primary)
                    Text(ByteCountFormatter.string(fromByteCount: Int64(asset.byteSize), countStyle: .file))
                        .font(.toile(.caption)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 44)
            }
            .padding(12)
            .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the file")
        .pdfViewer($shownPDF)
    }

    private var symbol: String {
        switch asset.kind {
        case .pdf: return "doc.richtext"
        case .word: return "doc.text"
        case .video: return "play.rectangle"
        case .image: return "photo"
        case .audio: return "waveform"
        case .other: return "doc"
        }
    }

    private func open() {
        let url = library.url(forRelativePath: asset.relativePath)
        Task {
            try? await library.ensureDownloaded(asset.relativePath)
            // PDFs stay in Toile; the viewer still offers Share and Open in Preview.
            if asset.kind == .pdf {
                shownPDF = PDFToShow(url: url, title: asset.originalFilename)
                return
            }
            #if os(macOS)
            NSWorkspace.shared.open(url)
            #else
            _ = await UIApplication.shared.open(url)
            #endif
        }
    }
}

#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
extension Image { init(platformImage: NSImage) { self.init(nsImage: platformImage) } }
#else
import UIKit
typealias PlatformImage = UIImage
extension Image { init(platformImage: UIImage) { self.init(uiImage: platformImage) } }
#endif


// MARK: - a text block you can format

/// Rich text editing, using the system's own editor rather than a hand-rolled one.
/// Formatting comes from one shared Format panel (Notes' panel): "Aa" above the
/// keyboard on iPhone and iPad, the Aa button and the Format menu on the Mac.
struct RichTextBlockEditor: View {
    @Bindable var block: Block
    var calc: PlainCalc? = nil
    let onEdit: () -> Void

    @State private var text = AttributedString()
    @State private var selection = AttributedTextSelection()
    @State private var loaded = false
    @State private var showingControls = false
    @State private var showingPanel = false
    @State private var lastSaved = AttributedString()
    @State private var formatter = TextFormatter()
    #if DEBUG
    @MainActor private static var demoFocused = false
    #endif
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextEditor(text: $text, selection: $selection)
                .font(.toile(.body))
                .focused($focused)
                // Room for the block's ⋯ in the corner, so it never sits on the words.
                .padding(.trailing, 20)
                .frame(minHeight: 28)
                .scrollContentBackground(.hidden)
                // The block grows with its words and never scrolls on its own, so a
                // drag that starts on writing moves the page, and puts the keyboard
                // away, the same as a drag on empty space.
                .scrollDisabled(true)
                // Writing sits on the page like text in a document; a tinted box
                // made every paragraph look like a form field.
                .overlay(alignment: .topLeading) {
                    if text.characters.isEmpty {
                        Text("Start writing, or press + below")
                            .font(.toile(.body))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 5)
                            .padding(.top, 1)
                            .allowsHitTesting(false)
                    }
                }

            #if os(macOS)
            if showingControls || showingPanel {
                HStack(spacing: 4) {
                    Button { showingPanel = true } label: {
                        Image(systemName: "textformat").frame(width: 22, height: 18)
                    }
                    .help("Format")
                    .popover(isPresented: $showingPanel, arrowEdge: .bottom) {
                        FormatPanel(formatter: formatter) { showingPanel = false; focused = true }
                    }
                    Spacer()
                }
                .buttonStyle(.borderless)
            }
            #endif
        }
        // The same card as a measurement block, so the page reads as one set of blocks.
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .onHover { showingControls = $0 }
        // The panel, the keyboard bar and the Format menu find this block through here.
        .focusedValue(\.textFormatter, formatter)
        #if os(iOS)
        // iPad: "Aa" in the keyboard's shortcuts bar for this block.
        .onChange(of: focused) { _, isFocused in
            if isFocused { KeyboardShortcutsBar.install(for: formatter) }
            else { FormatPanelRouter.shared.textLostFocus(formatter) }
        }
        #endif
        .onAppear {
            formatter.read = { formatState() }
            formatter.perform = { apply($0) }
            formatter.refocus = { focused = true }
            #if DEBUG
            // `-uiDemoFocus`: the first text block takes the cursor, to check the
            // keyboard bar in the simulator.
            if CommandLine.arguments.contains("-uiDemoFocus"), !Self.demoFocused {
                Self.demoFocused = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    focused = true
                    #if os(iOS)
                    // `-uiDemoSelect`: select the second word, open the panel, tap Bold.
                    if CommandLine.arguments.contains("-uiDemoSelect"), text.characters.count > 7 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            let a = text.characters.index(text.startIndex, offsetBy: 3)
                            let b = text.characters.index(text.startIndex, offsetBy: 7)
                            selection = AttributedTextSelection(range: a..<b)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                                FormatPanelRouter.shared.open(formatter)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    formatter.run(.bold)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                        let st = formatter.state
                                        DemoLog.write("after bold: bold=\(st.bold) sel=\(selectedOffsets) runs=\(text.runs.map { "\($0.inlinePresentationIntent?.rawValue ?? 0)" })")
                                    }
                                }
                            }
                        }
                    }
                    // `-uiDemoPanel`: then open the Format panel too.
                    if CommandLine.arguments.contains("-uiDemoPanel") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            FormatPanelRouter.shared.open(formatter)
                        }
                    }
                    #endif
                }
            }
            #endif
            load(); fillAnswers()
        }
        .onChange(of: text) { oldValue, newValue in
            // Pressing Return finishes a line: carry a list on, and work out any "=" lines.
            if newValue.characters.count(where: { $0 == "\n" }) == oldValue.characters.count(where: { $0 == "\n" }) + 1 {
                continueList()
            }
            if newValue.characters.count(where: { $0 == "\n" }) > oldValue.characters.count(where: { $0 == "\n" }) {
                fillAnswers()
            }
            persist(text)
            // Here the new text is certainly in place: tell the panel what it says.
            formatter.report(formatState())
        }
        // A measurement changed somewhere on the page: the answers follow.
        .onChange(of: calc?.signature) { _, _ in fillAnswers() }
    }

    // MARK: formatting

    /// Where the selection is, as character offsets.
    private var selectedOffsets: (lower: Int, upper: Int, isInsertion: Bool) {
        let start = text.startIndex
        switch selection.indices(in: text) {
        case .insertionPoint(let i):
            let o = text.characters.distance(from: start, to: i)
            return (o, o, true)
        case .ranges(let set):
            guard let first = set.ranges.first, let last = set.ranges.last else { return (0, 0, true) }
            return (text.characters.distance(from: start, to: first.lowerBound),
                    text.characters.distance(from: start, to: last.upperBound), false)
        }
    }

    private func formatState() -> FormatState {
        let s = selectedOffsets
        // At an insertion point, the text just before the cursor is what typing continues.
        let at = s.isInsertion ? max(0, s.lower - 1) : s.lower
        return TextFormatting.state(at: at, lineOffset: s.lower, in: text)
    }

    private func apply(_ action: FormatAction) {
        let state = formatState()
        switch action {
        case .bold:
            let on = !state.bold
            text.transformAttributes(in: &selection) { c in
                var intent = c.inlinePresentationIntent ?? []
                if on { intent.insert(.stronglyEmphasized) } else { intent.remove(.stronglyEmphasized) }
                c.inlinePresentationIntent = intent.isEmpty ? nil : intent
                c.font = TextFormatting.font(paragraph(of: c), bold: on, italic: intent.contains(.emphasized))
            }
        case .italic:
            let on = !state.italic
            text.transformAttributes(in: &selection) { c in
                var intent = c.inlinePresentationIntent ?? []
                if on { intent.insert(.emphasized) } else { intent.remove(.emphasized) }
                c.inlinePresentationIntent = intent.isEmpty ? nil : intent
                c.font = TextFormatting.font(paragraph(of: c), bold: intent.contains(.stronglyEmphasized), italic: on)
            }
        case .underline:
            let on = !state.underline
            text.transformAttributes(in: &selection) { $0.underlineStyle = on ? .single : nil }
        case .strikethrough:
            let on = !state.strikethrough
            text.transformAttributes(in: &selection) { c in
                var intent = c.inlinePresentationIntent ?? []
                if on { intent.insert(.strikethrough) } else { intent.remove(.strikethrough) }
                c.inlinePresentationIntent = intent.isEmpty ? nil : intent
                c.strikethroughStyle = on ? .single : nil
            }
        case .highlight(let colour):
            text.transformAttributes(in: &selection) { c in
                c.toileHighlight = colour?.rawValue
                c.backgroundColor = colour?.highlight
            }
        case .colour(let colour):
            text.transformAttributes(in: &selection) { c in
                c.toileColour = colour?.rawValue
                c.foregroundColor = colour?.color
            }
        case .paragraph(let style):
            let s = selectedOffsets
            text.transform(updating: &selection) {
                TextFormatting.setParagraph(style, from: s.lower, to: s.upper, in: &$0)
            }
            // An empty line has no letters to carry the style: set what typing will use.
            text.transformAttributes(in: &selection) { c in
                c.toileParagraph = style == .body ? nil : style.rawValue
                let intent = c.inlinePresentationIntent ?? []
                c.font = TextFormatting.font(style, bold: intent.contains(.stronglyEmphasized),
                                             italic: intent.contains(.emphasized))
            }
        case .list, .indent, .outdent, .quote:
            let s = selectedOffsets
            var updated = text
            let moves = TextFormatting.apply(action, from: s.lower, to: s.upper, in: &updated)
            guard !moves.isEmpty else { return }
            // Each marker change shifts everything after it; carry the cursor along.
            func shifted(_ offset: Int) -> Int {
                var o = offset
                for move in moves where move.line <= offset { o = max(move.line, o + move.delta) }
                return o
            }
            let lower = shifted(s.lower), upper = shifted(s.upper)
            text = updated
            let a = text.characters.index(text.startIndex, offsetBy: min(lower, text.characters.count))
            let b = text.characters.index(text.startIndex, offsetBy: min(upper, text.characters.count))
            selection = s.isInsertion ? AttributedTextSelection(insertionPoint: a)
                                      : AttributedTextSelection(range: a..<b)
        }
    }

    private func paragraph(of c: AttributeContainer) -> ParagraphStyle {
        c.toileParagraph.flatMap(ParagraphStyle.init(rawValue:)) ?? .body
    }

    /// Return after a list item: the next item gets its marker, or an empty item ends
    /// the list. After a heading, the new line goes back to body text.
    private func continueList() {
        let s = selectedOffsets
        guard s.isInsertion, s.lower > 0 else { return }
        let plain = String(text.characters)
        let newline = s.lower - 1
        guard newline < plain.count,
              plain[plain.index(plain.startIndex, offsetBy: newline)] == "\n" else { return }
        var updated = text
        if let cursor = TextFormatting.continueLine(afterNewlineAt: newline, in: &updated) {
            text = updated
            let i = text.characters.index(text.startIndex, offsetBy: min(cursor, text.characters.count))
            selection = AttributedTextSelection(insertionPoint: i)
        }
        if formatState().paragraph != .body, lineIsEmptyAtCursor() {
            text.transformAttributes(in: &selection) { c in
                c.toileParagraph = nil
                c.font = TextFormatting.font(.body, bold: false, italic: false)
                c.inlinePresentationIntent = nil
            }
        }
    }

    private func lineIsEmptyAtCursor() -> Bool {
        let s = selectedOffsets
        let plain = String(text.characters)
        guard let line = TextFormatting.lines(in: plain, from: s.lower, to: s.lower).first else { return true }
        return line.isEmpty
    }

    /// Writes the answer after every line ending in "=". Keeps the cursor where it was.
    private func fillAnswers() {
        guard loaded, let calc else { return }
        var filled = text
        calc.fill(&filled)
        guard filled != text else { return }
        text.transform(updating: &selection) { calc.fill(&$0) }
    }

    private func load() {
        guard !loaded else { return }
        // Toile's own keys say how the text should look; draw that now.
        text = TextFormatting.render(block.richText)
        lastSaved = PlainCalc.stripStyling(text)
        loaded = true
    }

    private func persist(_ newValue: AttributedString) {
        guard loaded else { return }
        // The marking on "=" lines is redrawn from the words every time; what is saved
        // is only the writer's own formatting.
        let newValue = PlainCalc.stripStyling(newValue)
        // Loading the editor assigns its text, which fires onChange. Writing that
        // straight back would be a save that changes nothing.
        guard newValue != lastSaved else { return }
        lastSaved = newValue
        let plain = RichText.plainText(newValue)

        // Pasting a bare address turns the block into a link rather than leaving
        // dead text on the page.
        if LinkDetection.isSingleURL(plain), let url = LinkDetection.normalizedURL(from: plain) {
            block.kind = .link
            block.urlString = url.absoluteString
            block.caption = LinkDetection.suggestedTitle(for: url)
            block.text = nil
            block.richTextData = nil
            onEdit()
            return
        }

        block.richText = newValue
        onEdit()
    }
}


/// Reading a picture off the clipboard, which each platform spells differently.
enum Pasteboard {
    static var hasImage: Bool { imageData() != nil }

    static func imageData() -> Data? {
        #if os(macOS)
        guard let item = NSPasteboard.general.pasteboardItems?.first else { return nil }
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = item.data(forType: type) {
                if type == .png { return data }
                if let rep = NSBitmapImageRep(data: data) {
                    return rep.representation(using: .png, properties: [:])
                }
            }
        }
        return nil
        #else
        return UIPasteboard.general.image?.pngData()
        #endif
    }
}


// MARK: - watching a linked video without leaving the app

/// Shows a service's own embed player. Nothing here reaches past that player to the
/// underlying file: this is the supported way to show someone else's video.
struct EmbeddedVideoView {
    let url: URL

    fileprivate func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Nothing plays until it is asked to, so opening a handout full of links
        // does not start a chorus of videos.
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        #if os(iOS)
        configuration.allowsInlineMediaPlayback = true
        #endif
        let view = WKWebView(frame: .zero, configuration: configuration)
        #if os(macOS)
        view.setValue(false, forKey: "drawsBackground")
        #else
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        #endif
        return view
    }

    fileprivate func load(_ view: WKWebView, coordinator: Coordinator) {
        guard coordinator.loaded != url else { return }
        coordinator.loaded = url
        // Wrapped in a page with a real web address, so the player knows where it
        // is shown; loaded bare, YouTube answers with "Error 153".
        view.loadHTMLString(LinkDetection.embedPage(for: url),
                            baseURL: URL(string: LinkDetection.embedOrigin))
    }

    final class Coordinator { var loaded: URL? }
    func makeCoordinator() -> Coordinator { Coordinator() }
}

#if os(macOS)
extension EmbeddedVideoView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeWebView() }
    func updateNSView(_ view: WKWebView, context: Context) { load(view, coordinator: context.coordinator) }
}
#else
extension EmbeddedVideoView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { makeWebView() }
    func updateUIView(_ view: WKWebView, context: Context) { load(view, coordinator: context.coordinator) }
}
#endif


// MARK: - chips

extension View {
    /// The soft pill used for the project, the tags and "+ tag".
    func chip(tinted: Bool, muted: Bool = false) -> some View {
        self
            .font(.toile(.callout))
            .foregroundStyle(muted ? Color.secondary : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(tinted ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.07),
                        in: Capsule())
    }
}

/// A tag. Click it to see every handout with it; hover for the × that removes it.
struct TagChip: View {
    let tag: String
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 5) {
            Text("#\(tag)")
            if hovering {
                Button(action: onRemove) {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(.plain)
                .help("Remove this tag")
            }
        }
        .chip(tinted: true)
        .contentShape(Capsule())
        .onTapGesture {
            NotificationCenter.default.post(name: .toileSearchRequested, object: "#\(tag)")
        }
        .onHover { hovering = $0 }
        .help("Show every handout tagged #\(tag)")
        .contextMenu { Button("Remove tag", systemImage: "tag.slash", role: .destructive, action: onRemove) }
        .fixedSize()
    }
}

/// The dashed "+ tag". Clicking it turns it into a field; Return adds the tag and
/// leaves the field open for another. Tags already used elsewhere are offered as
/// chips beside it, narrowed as you type, so a class is always spelled one way.
struct AddTagChip: View {
    @Binding var tags: [String]
    let suggestions: [String]
    /// Called after a tag is added, so the owner can update its search text.
    var onChange: () -> Void = {}
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        if editing {
            TextField("tag", text: $draft)
                .textFieldStyle(.plain)
                .font(.toile(.callout))
                .frame(width: 90)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay(Capsule().stroke(Color.accentColor.opacity(0.6), lineWidth: 1))
                .focused($focused)
                .onAppear { focused = true }
                .onSubmit {
                    if draft.trimmingCharacters(in: .whitespaces).isEmpty { editing = false }
                    else { commit() }
                }
                .onChange(of: draft) { _, typed in if typed.contains(",") { commit() } }
                .onChange(of: focused) { _, isFocused in
                    if !isFocused { commit(); editing = false }
                }
                #if os(macOS)
                // Escape backs out without adding anything. iPhone has no Escape key.
                .onExitCommand { draft = ""; editing = false }
                #endif
            ForEach(matches, id: \.self) { tag in
                Text("#\(tag)")
                    .chip(tinted: false, muted: true)
                    .onTapGesture { add(tag); draft = "" }
                    .fixedSize()
            }
        } else {
            Text("+ tag")
                .font(.toile(.callout))
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay(Capsule().stroke(Color.secondary.opacity(0.5),
                                          style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                .contentShape(Capsule())
                .onTapGesture { editing = true }
                .help("Add a tag")
                .fixedSize()
        }
    }

    private var matches: [String] {
        let unused = suggestions.filter { !tags.contains($0) }
        guard let typed = Tags.normalize(draft) else { return Array(unused.prefix(6)) }
        return Array(unused.filter { $0.hasPrefix(typed) }.prefix(6))
    }

    private func commit() {
        add(draft)
        draft = ""
    }

    private func add(_ raw: String) {
        let updated = Tags.adding(raw, to: tags)
        guard updated != tags else { return }
        tags = updated
        onChange()
    }
}

/// Lays chips out left to right and wraps onto a new line when the row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing; x = 0; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing; x = bounds.minX; rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}


/// Copying blocks between pages. The blocks go on the clipboard in Toile's own form,
/// which keeps every detail, and as plain text, so pasting into Notes or Mail gives
/// readable words rather than nothing.
enum BlockClipboard {
    static func copy(_ blocks: [Block]) {
        let clip = BlockClip(blocks: blocks)
        guard let data = clip.encoded() else { return }
        #if os(macOS)
        let board = NSPasteboard.general
        board.clearContents()
        board.setData(data, forType: NSPasteboard.PasteboardType(BlockClip.pasteboardType))
        board.setString(clip.plainText, forType: .string)
        #else
        UIPasteboard.general.setItems([[
            BlockClip.pasteboardType: data,
            UTType.plainText.identifier: clip.plainText
        ]])
        #endif
    }

    static func read() -> BlockClip? {
        #if os(macOS)
        guard let data = NSPasteboard.general.data(forType: NSPasteboard.PasteboardType(BlockClip.pasteboardType))
        else { return nil }
        #else
        guard let data = UIPasteboard.general.data(forPasteboardType: BlockClip.pasteboardType)
        else { return nil }
        #endif
        return BlockClip.decode(data)
    }
}


/// A PDF on its way to the Save dialog.
struct PDFFile: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    let data: Data
    /// The file name offered in the dialog, without ".pdf".
    let name: String

    init(data: Data, name: String) { self.data = data; self.name = name }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        name = "Handout"
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

extension View {
    /// Shows the Save dialog whenever a PDF is waiting. Saving needs no message after
    /// it: the dialog closing is the confirmation. Only a failure is reported.
    func pdfSaveDialog(_ file: Binding<PDFFile?>, onError: @escaping (String) -> Void) -> some View {
        fileExporter(isPresented: Binding(get: { file.wrappedValue != nil },
                                          set: { if !$0 { file.wrappedValue = nil } }),
                     document: file.wrappedValue,
                     contentType: .pdf,
                     defaultFilename: file.wrappedValue?.name ?? "Handout") { result in
            if case .failure(let error) = result {
                onError("Couldn't save the PDF: \(error.localizedDescription)")
            }
            file.wrappedValue = nil
        }
    }
}
