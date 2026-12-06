import SwiftUI
import SwiftData
import ToileCore
import UniformTypeIdentifiers
import PhotosUI

struct MeasurementBlockView: View {
    @Bindable var block: Block
    /// Measurement sheets published by other handouts in this project. Their rows can
    /// be pulled into any row here, so a draft is built from the client's own numbers
    /// rather than from numbers copied by hand.
    var sharedSheets: [MeasurementSheet.Shared] = []
    /// The page's own actions for this block (move, duplicate, delete), shown at the
    /// bottom of the block's one ⋯ menu.
    var blockMenu: AnyView? = nil

    @State private var sheet = MeasurementSheet()
    @State private var drafts: [UUID: String] = [:]
    @State private var editingFormula: UUID?
    @State private var loaded = false
    @State private var showWorkingUnitWarning = false
    @State private var hovered: String?
    /// Which measurement field has the keyboard. Clearing it is what makes a value
    /// look put away: the focus ring goes, the selection goes, the number stays.
    @FocusState private var focusedRow: UUID?
    @FocusState private var titleFocused: Bool
    @Environment(\.isCompactWidth) private var compact
    /// Which row is having its name picked, and what has been typed into the search.
    @State private var namingRow: UUID?
    @State private var nameQuery = ""
    /// Where the cursor is in the formula being edited, so a tapped row or sign
    /// lands where you are rather than at the end.
    @State private var formulaSelection: TextSelection?
    @FocusState private var formulaFocused: Bool

    private var externalValues: [String: Value] {
        MeasurementSheet.externalValues(from: sharedSheets)
    }
    private var references: [(display: String, insert: String)] {
        MeasurementSheet.referenceNames(from: sharedSheets)
    }
    private var externalSources: [String: String] {
        MeasurementSheet.externalSources(from: sharedSheets)
    }
    private var solution: SheetSolution {
        sheet.solve(external: externalValues, sources: externalSources)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            // The figure is a companion to the rows; on a narrow page there is no
            // room beside them, so it steps aside.
            if showsFigure && !compact {
                HStack(alignment: .top, spacing: 16) {
                    CroquisView(highlighted: hovered, figure: Croquis.figure(for: sheet))
                        .frame(width: 150, height: 375)
                        .padding(.top, 4)
                    rows
                }
            } else {
                rows
            }
            footer
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .onAppear(perform: load)
        #if DEBUG
        // `-uiDemoFormula` opens the first worked-out row's formula editor at launch,
        // so the tappable rows and the operator bar can be seen in the simulator.
        .onAppear {
            guard CommandLine.arguments.contains("-uiDemoFormula"),
                  editingFormula == nil,
                  let first = sheet.rows.first(where: { !$0.isInput }) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                editingFormula = first.id
                formulaFocused = true
            }
        }
        #endif
        .onChange(of: focusedRow) { previous, _ in
            // Clicking into another field, or anywhere else, commits what you typed.
            // Without this, a number you entered and then clicked away from is lost,
            // which is the same bug wearing different clothes.
            guard let previous,
                  let row = sheet.rows.first(where: { $0.id == previous }) else { return }
            commitInput(row)
        }
    }

    // MARK: header

    /// Name, units and ⋯ on one line where they fit; on a narrow page the controls
    /// move under the name rather than pushing off the screen.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { headerName; Spacer(minLength: 8); headerControls }
            VStack(alignment: .leading, spacing: DS.Space.s) {
                headerName
                HStack(spacing: 10) { Spacer(minLength: 0); headerControls }
            }
        }
    }

    private var headerName: some View {
            // The block's own name: "Bodice", "Sleeve", "Model". Click it to rename;
            // left empty it reads "Measurements".
            HStack(spacing: 6) {
                Image(systemName: "ruler")
                    .foregroundStyle(.secondary)
                // The default name reads as a real title, not a faded placeholder.
                // Drawn under the field rather than as its prompt: iOS fades prompts
                // whatever colour they are given.
                TextField("Name", text: Binding(
                    get: { block.caption ?? "" },
                    set: { block.caption = $0.isEmpty ? nil : $0 }
                ), prompt: Text(""))
                .background(alignment: .leading) {
                    if (block.caption ?? "").isEmpty {
                        Text("Measurements").allowsHitTesting(false)
                    }
                }
                .textFieldStyle(.plain)
                .font(.toile(.headline))
                .lineLimit(1)
                .focused($titleFocused)
                .onSubmit { titleFocused = false }
                .frame(maxWidth: 280, alignment: .leading)
                .help("Rename")
            }
    }

    @ViewBuilder
    private var headerControls: some View {
            // Only the unit toggle sits on the row: it is the control used constantly.
            // Everything else lives behind the gear, where it has room for a real label.
            Picker("Show in", selection: Binding(
                get: { sheet.displayUnit },
                set: { sheet.displayUnit = $0; persist() }
            )) {
                // Inches first: it is what the coursework is written in.
                Text("inches").tag(LengthUnit.inch)
                Text("cm").tag(LengthUnit.cm)
                Text("mm").tag(LengthUnit.mm)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 180)

            Menu {
                if sheet.displayUnit.isImperial {
                    Section("Round to the nearest") {
                        ForEach(FractionPrecision.allCases, id: \.self) { option in
                            Button {
                                sheet.precision = option
                                persist()
                            } label: {
                                Label("\(option.label) inch",
                                      systemImage: option == sheet.precision ? "checkmark" : "ruler")
                            }
                        }
                    }
                }
                Section {
                    Button("Rename\u{2026}", systemImage: "pencil") { titleFocused = true }
                }
                Section {
                    Button(block.sharedName == nil
                           ? "Share with project\u{2026}"
                           : "Stop sharing (\(block.sharedName ?? ""))",
                           systemImage: block.sharedName == nil ? "person.2" : "person.2.slash") {
                        if block.sharedName == nil {
                            // Default to the handout's own name: that is what the
                            // person will look for in another handout's list.
                            let suggested = block.handout?.title ?? "Measurements"
                            block.sharedName = suggested.isEmpty ? "Measurements" : suggested
                        } else {
                            block.sharedName = nil
                        }
                    }
                }
                Section("Formulas read bare numbers as") {
                    ForEach([LengthUnit.inch, .cm, .mm], id: \.self) { unit in
                        Button {
                            if unit != sheet.workingUnit {
                                sheet.workingUnit = unit
                                persist()
                                showWorkingUnitWarning = true
                            }
                        } label: {
                            Label(unit.shortName,
                                  systemImage: unit == sheet.workingUnit ? "checkmark" : "ruler")
                        }
                    }
                }
                if let blockMenu {
                    Divider()
                    blockMenu
                }
            } label: {
                Image(systemName: "ellipsis")
                // The dots alone are short; this gives the button the height of the
                // controls beside it.
                .frame(width: 18, height: 18)
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
    }

    // MARK: rows

    /// The figure earns its space only on a sheet that is mostly body measurements.
    private var showsFigure: Bool {
        sheet.rows.filter { $0.standardID.map(Croquis.canShow) == true }.count >= 3
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(sheet.rows) { row in
                rowView(row)
                if row.id != sheet.rows.last?.id { Divider().opacity(0.4) }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: SheetRow) -> some View {
        let error = solution.error(row.key)

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Button {
                    // While a formula is being built, a row is something to put
                    // into it, the way a spreadsheet works. Otherwise it is a name
                    // to change.
                    if let editing = editingFormula, editing != row.id {
                        insertIntoFormula(FormulaEditing.reference(to: row.label))
                    } else if editingFormula == nil {
                        nameQuery = ""
                        namingRow = row.id
                    }
                } label: {
                    Text(row.label.isEmpty ? "Untitled row" : row.label)
                        // Names line up in a column where there is room, and wrap
                        // to share the width where there is not.
                        .frame(width: compact ? nil : 250, alignment: .leading)
                        .frame(maxWidth: compact ? .infinity : nil, alignment: .leading)
                        .lineLimit(2)
                        .foregroundStyle(row.isInput ? Color.primary : Color.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(editingFormula != nil && editingFormula == row.id)
                // Lit while a formula is open, so it reads as something to tap into
                // it; the row being written is dimmed, since it cannot use itself.
                .background(rowIsInsertable(row)
                            ? Color.accentColor.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .opacity(editingFormula != nil && editingFormula == row.id ? 0.4 : 1)
                .help(editingFormula == nil ? "Pick a standard name, or type your own"
                                            : "Tap to put this row in the formula")
                .popover(isPresented: Binding(get: { namingRow == row.id },
                                              set: { if !$0 { namingRow = nil } })) {
                    namePicker(for: row)
                }

                if row.isInput, let from = solution.inherited[row.key] {
                    // Coming from the project. Typing here overrides it.
                    Text(sheet.displayText(for: row.key, in: solution))
                        .monospacedDigit()
                        .frame(width: DS.numberFieldWidth(compact: compact), alignment: .trailing)
                    Text(unitHint)
                        .font(.toile(.caption)).foregroundStyle(.secondary)
                        .frame(width: 30, alignment: .leading)
                    Label(from, systemImage: "link")
                        .font(.toile(.caption2))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if row.isInput {
                    TextField("\u{2014}", text: binding(for: row))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: DS.numberFieldWidth(compact: compact))
                        .multilineTextAlignment(.trailing)
                        .focused($focusedRow, equals: row.id)
                        .onSubmit {
                            commitInput(row)
                            // Dropping focus is the whole point: a field still ringed
                            // and still selected reads as "not saved yet".
                            focusedRow = nil
                        }
                    // A plain number (an ease factor, a percentage) has no unit, and
                    // labelling it with one is a lie about what the value is.
                    Text(row.kind == .scalar ? "" : unitHint)
                        .font(.toile(.caption))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, alignment: .leading)
                } else {
                    Text(sheet.displayText(for: row.key, in: solution))
                        .monospacedDigit()
                        .frame(width: DS.numberFieldWidth(compact: compact), alignment: .trailing)
                        .foregroundStyle(error == nil ? .primary : .secondary)
                    Spacer().frame(width: 30)
                }

                if !compact { Spacer() }

                // On a narrow page the formula hint goes under the row instead.
                if !row.isInput && !compact {
                    // Shown with row names and proper signs; the stored formula keeps
                    // its stable keys and appears only when you edit it.
                    Button { beginEditingFormula(row) } label: {
                        Label(FormulaDisplay.humanReadable(row.formula ?? "", in: sheet),
                              systemImage: "function")
                            .font(.toile(.caption))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .buttonStyle(.plain)
                    .help("Edit the formula: \(row.formula ?? "")")
                }

                Menu {
                    if !row.isInput {
                        Button("Edit formula\u{2026}", systemImage: "function") {
                            beginEditingFormula(row)
                        }
                    }
                    if !references.isEmpty {
                        Menu("Pull from", systemImage: "arrow.down.left") {
                            ForEach(references, id: \.insert) { reference in
                                Button(reference.display, systemImage: "ruler") { pull(reference.insert, into: row) }
                            }
                        }
                    }
                    Button(row.isInput ? "Make it a formula" : "Make it something I type in",
                           systemImage: row.isInput ? "function" : "keyboard") {
                        toggleRowMode(row)
                    }
                    Button(row.kind == .length ? "Treat as a plain number" : "Treat as a measurement",
                           systemImage: row.kind == .length ? "number" : "ruler") {
                        setKind(row, row.kind == .length ? .scalar : .length)
                    }
                    Button("Rename\u{2026}", systemImage: "pencil") {
                        nameQuery = row.label
                        namingRow = row.id
                    }
                    Divider()
                    Button("Delete row", systemImage: "trash", role: .destructive) { deleteRow(row) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            if !row.isInput && compact && editingFormula != row.id {
                Button { beginEditingFormula(row) } label: {
                    Label(FormulaDisplay.humanReadable(row.formula ?? "", in: sheet),
                          systemImage: "function")
                        .font(.toile(.caption))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(2)
                }
                .buttonStyle(.plain)
            }

            if editingFormula == row.id {
                TextField("Formula: tap a row, or write it",
                          text: formulaBinding(for: row), selection: $formulaSelection)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .focused($formulaFocused)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit { finishEditingFormula() }
                    #if os(iOS)
                    .toolbar { formulaKeyboardBar(for: row) }
                    #endif
                #if os(macOS)
                // No keyboard bar on the Mac: the signs sit under the field instead.
                formulaSigns(for: row)
                #endif
            }

            if let error, !sheet.isAwaiting(row.key, in: solution) {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                    .font(.toile(.caption))
                    .foregroundStyle(Color.orange)
                    .padding(.leading, 250)
            }
        }
        .padding(.vertical, 5)
        .background((hovered != nil && hovered == row.standardID)
                    ? Color.accentColor.opacity(0.10) : Color.clear)
        .onHover { inside in
            guard let id = row.standardID, Croquis.canShow(id) else { return }
            hovered = inside ? id : (hovered == id ? nil : hovered)
        }
    }

    /// The standard vocabulary, searchable, with the option to invent a name.
    ///
    /// Picking from the list is what makes a row the same measurement as the one on
    /// another sheet, so a draft can pull the client's number without being pointed
    /// at it. A name typed by hand is kept as typed and simply has no standard.
    private func namePicker(for row: SheetRow) -> some View {
        let typed = nameQuery.trimmingCharacters(in: .whitespaces)
        let groups = StandardMeasurements.grouped(StandardMeasurements.search(typed))
        let isNew = !typed.isEmpty && StandardMeasurements.find(typed) == nil

        return VStack(alignment: .leading, spacing: 8) {
            TextField("Search, or type a new name", text: $nameQuery)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !typed.isEmpty { rename(row, to: typed) } }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                        Text(group.group)
                            .font(.toile(.caption2))
                            .foregroundStyle(Color.secondary)
                            .padding(.top, 8)
                            .padding(.bottom, 2)
                        ForEach(group.items) { item in
                            Button { rename(row, to: item.label) } label: {
                                HStack(spacing: 6) {
                                    Text(item.label)
                                        .foregroundStyle(Color.primary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 4)
                                    if row.standardID == item.id {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(height: 240)

            if isNew {
                Divider()
                Button { rename(row, to: typed) } label: {
                    Label("Use \u{201C}\(typed)\u{201D}", systemImage: "plus")
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 330)
    }

    /// Only the label and the standard change. The key stays as it was, so a formula
    /// that already references this row keeps working; names resolve against the
    /// label too, so the new name works straight away as well.
    private func rename(_ row: SheetRow, to newLabel: String) {
        guard let index = sheet.rows.firstIndex(where: { $0.id == row.id }) else { return }
        sheet.rows[index].label = newLabel
        sheet.rows[index].standardID = StandardMeasurements.find(newLabel)?.id
        namingRow = nil
        nameQuery = ""
        persist()
    }

    private var unitHint: String {
        sheet.displayUnit.isImperial ? "in" : sheet.displayUnit.shortName
    }

    // MARK: footer

    private var footer: some View {
        HStack {
            Button {
                addRow()
            } label: {
                Label("Add row", systemImage: "plus")
            }
            if let shared = block.sharedName {
                Label("Shared as \u{201C}\(shared)\u{201D}", systemImage: "square.on.square")
                    .font(.toile(.caption2))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(sharedSheets.isEmpty
                 ? "Write a formula in words or signs: front armhole / 3, or half of front armhole. Bare numbers are \(sheet.workingUnit.shortName)."
                 : "Write a formula in words or signs: front armhole / 3, or half of front armhole. Bare numbers are \(sheet.workingUnit.shortName), and rows shared with this project can be named too.")
                .font(.toile(.caption2))
                .foregroundStyle(.secondary)
        }
        .alert("Formulas now read plain numbers as \(sheet.workingUnit.shortName)",
               isPresented: $showWorkingUnitWarning) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Values you typed in are unchanged, but a formula such as “bust/8 + 10.5” now adds 10.5 \(sheet.workingUnit.shortName). Check the rows below.")
        }
    }

    // MARK: editing

    private func load() {
        guard !loaded else { return }
        sheet = block.sheet ?? MeasurementSheet(rows: [], workingUnit: .cm, displayUnit: .cm)
        refreshDrafts()
        loaded = true
        #if DEBUG
        // Opens a formula for a screenshot, so the tapping bar and the lit rows can
        // be looked at without a finger.
        if CommandLine.arguments.contains("-uiDemoFormula"), sheet.rows.count > 1 {
            if sheet.rows[1].formula == nil {
                sheet.rows[1].formula = "[\(sheet.rows[0].label)] / 2"
                sheet.rows[1].inputValue = nil
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                beginEditingFormula(sheet.rows[1])
            }
        }
        #endif
    }

    private func refreshDrafts() {
        let current = solution
        for row in sheet.rows where row.isInput {
            if let v = current.value(row.key) {
                drafts[row.id] = v.kind == .scalar
                    ? ToileFormatter.plain(v.n)
                    : plainNumber(v.n)
            } else {
                drafts[row.id] = ""
            }
        }
    }

    /// The editable text of an input cell: the number alone, with no unit, so typing
    /// over it is quick.
    private func plainNumber(_ mm: Double) -> String {
        if sheet.displayUnit.isImperial {
            return ToileFormatter.inches(mm, precision: sheet.precision, useVulgarFractions: false)
                .replacingOccurrences(of: "\"", with: "")
        }
        return ToileFormatter.metric(mm, unit: sheet.displayUnit)
            .replacingOccurrences(of: " \(sheet.displayUnit.shortName)", with: "")
    }

    private func binding(for row: SheetRow) -> Binding<String> {
        Binding(
            get: { drafts[row.id] ?? "" },
            set: { drafts[row.id] = $0 }
        )
    }

    // MARK: building a formula by tapping

    /// Whether this row can be tapped into the formula being written.
    private func rowIsInsertable(_ row: SheetRow) -> Bool {
        guard let editing = editingFormula else { return false }
        return editing != row.id
    }

    private func beginEditingFormula(_ row: SheetRow) {
        editingFormula = row.id
        formulaSelection = nil
        formulaFocused = true
    }

    private func finishEditingFormula() {
        editingFormula = nil
        formulaSelection = nil
        formulaFocused = false
        persist()
    }

    /// Where the cursor sits in the formula, as a count of characters. With no
    /// selection yet — the field has only just opened — that is the end.
    private func cursorOffset(in text: String) -> Int {
        guard let selection = formulaSelection else { return text.count }
        switch selection.indices {
        case .selection(let range):
            return text.distance(from: text.startIndex, to: range.upperBound)
        case .multiSelection(let set):
            return set.ranges.last.map { text.distance(from: text.startIndex, to: $0.upperBound) } ?? text.count
        @unknown default:
            return text.count
        }
    }

    /// Puts a row's name or a sign in at the cursor and leaves the cursor after it,
    /// so taps build the formula left to right.
    private func insertIntoFormula(_ piece: String) {
        guard let id = editingFormula,
              let index = sheet.rows.firstIndex(where: { $0.id == id }) else { return }
        let current = sheet.rows[index].formula ?? ""
        let result = FormulaEditing.insert(piece, into: current, at: cursorOffset(in: current))
        sheet.rows[index].formula = result.text
        moveCursor(to: result.cursor, in: result.text)
        persist()
    }

    private func backspaceFormula() {
        guard let id = editingFormula,
              let index = sheet.rows.firstIndex(where: { $0.id == id }) else { return }
        let current = sheet.rows[index].formula ?? ""
        let result = FormulaEditing.backspace(current, at: cursorOffset(in: current))
        sheet.rows[index].formula = result.text
        moveCursor(to: result.cursor, in: result.text)
        persist()
    }

    private func moveCursor(to offset: Int, in text: String) {
        let clamped = min(max(offset, 0), text.count)
        formulaSelection = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: clamped))
    }

    /// The signs, as buttons. Used above the keyboard on iPhone and iPad, and under
    /// the field on the Mac.
    @ViewBuilder
    private func formulaSigns(for row: SheetRow) -> some View {
        HStack(spacing: 2) {
            ForEach(FormulaEditing.operators, id: \.inserted) { sign in
                Button { insertIntoFormula(sign.inserted) } label: {
                    Text(sign.shown)
                        .font(.system(size: 17, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sign.name)
            }
            Button { backspaceFormula() } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete")
            // Done keeps its own width. The signs share what is left, so a narrow
            // phone shrinks them rather than truncating the one way out of here.
            Button("Done") { finishEditingFormula() }
                .font(.toile(.callout).weight(.semibold))
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .contentShape(Rectangle())
                .fixedSize()
                .layoutPriority(1)
        }
    }

    /// The rows, as chips, for a sheet too long to reach while the keyboard is up.
    @ViewBuilder
    private func formulaRowChips(for row: SheetRow) -> some View {
        let others = sheet.rows.filter { FormulaEditing.canReference($0, from: row) }
        if others.count > 6 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(others) { other in
                        Button { insertIntoFormula(FormulaEditing.reference(to: other.label)) } label: {
                            Text(other.label.isEmpty ? "Untitled row" : other.label)
                                .font(.toile(.caption))
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(height: 32)
        }
    }

    /// The bar above the keyboard while a formula is open, drawn the way the text
    /// block's tools are: one glass capsule floating clear of the keyboard.
    #if os(iOS)
    @ToolbarContentBuilder
    private func formulaKeyboardBar(for row: SheetRow) -> some ToolbarContent {
        ToolbarItem(placement: .keyboard) {
            VStack(spacing: 4) {
                formulaRowChips(for: row)
                formulaSigns(for: row)
            }
            .padding(.horizontal, 6)
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 18))
            .padding(.bottom, 8)
        }
        .sharedBackgroundVisibility(.hidden)
    }
    #endif

    private func formulaBinding(for row: SheetRow) -> Binding<String> {
        Binding(
            get: { row.formula ?? "" },
            set: { text in
                guard let index = sheet.rows.firstIndex(where: { $0.id == row.id }) else { return }
                sheet.rows[index].formula = text
            }
        )
    }

    private func commitInput(_ row: SheetRow) {
        guard let index = sheet.rows.firstIndex(where: { $0.id == row.id }) else { return }
        let text = drafts[row.id] ?? ""
        if row.kind == .scalar {
            sheet.rows[index].inputValue = Double(text.trimmingCharacters(in: .whitespaces))
        } else {
            sheet.rows[index].inputValue = ToileFormatter.parseInput(text, unit: sheet.displayUnit)
        }
        persist()
        refreshDrafts()
    }

    private func addRow() {
        let existing = Set(sheet.rows.map(\.key))
        let label = "Row \(sheet.rows.count + 1)"
        sheet.rows.append(SheetRow(key: SheetRow.makeKey(from: label, existing: existing), label: label))
        persist()
        refreshDrafts()
    }

    private func deleteRow(_ row: SheetRow) {
        sheet.rows.removeAll { $0.id == row.id }
        drafts[row.id] = nil
        persist()
    }

    private func toggleRowMode(_ row: SheetRow) {
        guard let index = sheet.rows.firstIndex(where: { $0.id == row.id }) else { return }
        if sheet.rows[index].isInput {
            sheet.rows[index].formula = ""
            editingFormula = row.id
        } else {
            sheet.rows[index].formula = nil
        }
        persist()
        refreshDrafts()
    }

    /// Points a row at a measurement recorded in another handout of this project.
    /// The row becomes derived, so changing the client's measurement updates the draft.
    private func pull(_ reference: String, into row: SheetRow) {
        guard let index = sheet.rows.firstIndex(where: { $0.id == row.id }) else { return }
        sheet.rows[index].formula = reference
        sheet.rows[index].inputValue = nil
        persist()
        refreshDrafts()
    }

    private func setKind(_ row: SheetRow, _ kind: ValueKind) {
        guard let index = sheet.rows.firstIndex(where: { $0.id == row.id }) else { return }
        sheet.rows[index].kind = kind
        persist()
        refreshDrafts()
    }

    private func persist() {
        block.sheet = sheet
        block.handout?.reindex()
    }
}

// MARK: - the figure

/// A front-view figure that shows where a measurement is taken. Hovering a row in the
/// sheet lights up the matching place on the body.
struct CroquisView: View {
    let highlighted: String?
    var figure: Croquis.Figure = .womens

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                // The figure traced from the measurement form itself, so the app shows
                // the same drawing the paper does.
                Image(figure == .mens ? "croquis_mens" : "croquis_womens")
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .foregroundStyle(.primary.opacity(0.55))

                Canvas { context, _ in
                    guard let highlighted else { return }
                    func at(_ p: CGPoint) -> CGPoint {
                        CGPoint(x: p.x * size.width, y: p.y * size.height)
                    }
                    let behind = Croquis.behindTheBody.contains(highlighted)
                    let style = StrokeStyle(lineWidth: 3,
                                            lineCap: .round,
                                            lineJoin: .round,
                                            dash: behind ? [5, 4] : [])

                    for mark in Croquis.marks(for: highlighted) {
                        var path = Path()
                        switch mark {
                        case .line(let a, let b):
                            path.move(to: at(a)); path.addLine(to: at(b))
                        case .path(let points):
                            guard let first = points.first else { continue }
                            path.move(to: at(first))
                            for point in points.dropFirst() { path.addLine(to: at(point)) }
                        case .girth(let y, let halfWidth):
                            // A circumference seen from the front: a flattened ellipse,
                            // which reads as "round the body" rather than "across it".
                            let height = max(6, size.height * 0.012)
                            path.addEllipse(in: CGRect(
                                x: (Croquis.centre - halfWidth) * size.width,
                                y: y * size.height - height / 2,
                                width: halfWidth * 2 * size.width,
                                height: height))
                        }
                        context.stroke(path, with: .color(.accentColor), style: style)
                    }
                }
            }
        }
        .accessibilityLabel(highlighted.flatMap(StandardMeasurements.label(for:))
                            ?? "Figure showing where measurements are taken")
    }
}

// MARK: - Table block

/// A small editable grid on the same card as a measurement block: a name at the top,
/// column titles, a row per line, and a Total row for the columns that add up.
/// Right-click a row to insert or delete it, a column title to change how it adds
/// up or to remove it.
struct TableBlockView: View {
    @Bindable var block: Block
    var blockMenu: AnyView? = nil
    let onEdit: () -> Void

    /// Edited here and written back to the block, so typing does not decode and
    /// re-encode the whole table on every key.
    @State private var table = TableData(columns: [.init("Item")])
    @State private var loaded = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            header
            Divider()
            grid
            Button { table.addRow() } label: {
                Label("Add row", systemImage: "plus")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .onAppear {
            table = block.table ?? TableData(columns: [.init("Item"), .init("Amount", numeric: true)], emptyRows: 3)
            loaded = true
        }
        .onChange(of: table) { _, new in
            guard loaded, new != block.table else { return }
            block.table = new
            onEdit()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "tablecells").foregroundStyle(.secondary)
            TextField("Name", text: Binding(
                get: { block.caption ?? "" },
                set: { block.caption = $0.isEmpty ? nil : $0; onEdit() }
            ), prompt: Text("Table").foregroundStyle(.primary))
            .textFieldStyle(.plain)
            .font(.toile(.headline))
            .focused($titleFocused)
            .onSubmit { titleFocused = false }
            .frame(maxWidth: 280, alignment: .leading)
            Spacer()
            Menu {
                Section {
                    Button("Rename\u{2026}", systemImage: "pencil") { titleFocused = true }
                    Button("Add Row", systemImage: "plus") { table.addRow() }
                    Button("Add Column", systemImage: "plus") { table.addColumn() }
                    Toggle("Show Total", isOn: $table.showsTotal)
                }
                if let blockMenu {
                    Divider()
                    blockMenu
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 18, height: 18)
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
    }

    private var grid: some View {
        Grid(alignment: .leading, horizontalSpacing: DS.Space.m, verticalSpacing: 0) {
            GridRow {
                ForEach($table.columns) { $column in
                    // No placeholder: a pattern card's second column has no heading,
                    // and a grey "Column" there reads like a real label.
                    TextField("Column", text: $column.title, prompt: Text(""))
                        .textFieldStyle(.plain)
                        .font(.toile(.footnote))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: width(for: column), alignment: .leading)
                        .contextMenu {
                            Toggle("Adds Up in Total", isOn: $column.isNumeric)
                            Button("Delete Column", systemImage: "trash", role: .destructive) { table.removeColumn(column.id) }
                                .disabled(table.columns.count < 2)
                        }
                }
            }
            .padding(.bottom, DS.Space.s)

            ForEach($table.rows) { $row in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    if row.isHeading && !row.isNamedHeading {
                        // The rule above this row is the whole of it.
                        Color.clear.frame(height: 1)
                            .gridCellColumns(max(table.columns.count, 1))
                    } else if row.isHeading {
                        // One band across the whole table: the other columns hold
                        // nothing a heading could say.
                        TextField("", text: cell($row, 0))
                            .textFieldStyle(.plain)
                            .font(.toile(.caption).weight(.semibold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(DS.Palette.headingLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .gridCellColumns(max(table.columns.count, 1))
                    } else {
                        ForEach(table.columns.indices, id: \.self) { index in
                            // The first column names the row and is usually the
                            // longest; it wraps rather than ending in an ellipsis,
                            // which on a narrow screen hid most of the name.
                            TextField("", text: cell($row, index), axis: index == 0 ? .vertical : .horizontal)
                                .textFieldStyle(.plain)
                                .font(.toile(.callout))
                                .monospacedDigit()
                                .lineLimit(index == 0 ? 3 : 1)
                                .frame(maxWidth: width(for: table.columns[index]), alignment: .leading)
                        }
                    }
                }
                // A heading with no words is a plain break, the way a printed card
                // rules a line between groups it does not name: no band, no label.
                .padding(.vertical, row.isHeading ? (row.isNamedHeading ? 7 : 2) : 6)
                .padding(.horizontal, row.isHeading ? DS.Space.s : 0)
                .background(row.isNamedHeading ? DS.Palette.tableHeading : .clear)
                .contextMenu {
                    Button(row.isHeading ? "Make it a normal row" : "Make it a heading",
                           systemImage: row.isHeading ? "tablecells" : "textformat.size.smaller") {
                        row.isHeading.toggle()
                    }
                    Button("Insert Row Below", systemImage: "text.insert") { table.addRow(after: row.id) }
                    Button("Delete Row", systemImage: "trash", role: .destructive) { table.removeRow(row.id) }
                }
            }

            if table.showsTotal {
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(table.columns.indices, id: \.self) { index in
                        Text(index == 0 ? "Total" : table.totalText(ofColumn: index))
                            .font(.toile(.callout).bold())
                            .monospacedDigit()
                            .frame(maxWidth: width(for: table.columns[index]), alignment: .leading)
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    /// Number columns stay narrow; text columns share the rest.
    private func width(for column: TableData.Column) -> CGFloat? {
        column.isNumeric ? 90 : .infinity
    }

    private func cell(_ row: Binding<TableData.Row>, _ index: Int) -> Binding<String> {
        Binding(
            get: { index < row.wrappedValue.cells.count ? row.wrappedValue.cells[index] : "" },
            set: { value in
                if index < row.wrappedValue.cells.count { row.wrappedValue.cells[index] = value }
            })
    }
}

// MARK: - Pattern card block

/// A pattern card laid out like the printed form: the style's details in two
/// columns around a round flat sketch, then Pieces beside Sketches and Notes beside
/// Swatches. Every line can be typed in; pictures go in by clicking or dropping.
/// On a phone the panels stack, since two side by side would be too narrow to use.
#if DEBUG
/// Simulator checks only: a log in the app's temporary folder.
enum DemoLog {
    @MainActor static var imported = false
    nonisolated static func write(_ line: String) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("toile-demo.log")
        let text = line + "\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(Data(text.utf8)); try? handle.closeFile()
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
#endif

struct PatternCardBlockView: View {
    @Bindable var block: Block
    let library: LibraryStore
    var blockMenu: AnyView? = nil
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @State private var card = PatternCard()
    @State private var loaded = false
    @State private var selectedPicture: UUID?

    /// Where a picture goes.
    private enum Slot: Identifiable { case flat, sketches, swatches; var id: Self { self } }

    @Environment(\.isCompactWidth) private var compact
    private var sideBySide: Bool { !compact }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            HStack {
                Spacer()
                menu
            }
            .padding(.bottom, -DS.Space.l)
            header
            pair(panel("Pieces") { piecesTable }, panel("Sketches") { pictures(.sketches, card.sketches) })
            pair(panel("Notes") { notesList }, panel("Swatches") { pictures(.swatches, card.swatches) })
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .onAppear {
            #if DEBUG
            DemoLog.write("card appear: state=\(card.sketches.count) saved=\(block.card?.sketches.count ?? -1) loaded=\(loaded)")
            #endif
            card = block.card ?? PatternCard()
            loaded = true
            #if DEBUG
            if CommandLine.arguments.contains("-uiDemoCardImport"), !DemoLog.imported {
                DemoLog.imported = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    add([URL(fileURLWithPath: "/tmp/wayne-test.png")], to: .sketches)
                    DemoLog.write("after add: state=\(card.sketches.count) saved=\(block.card?.sketches.count ?? -1)")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        DemoLog.write("before export: state=\(card.sketches.count) saved=\(block.card?.sketches.count ?? -1)")
                        NotificationCenter.default.post(name: .toileExportRequested, object: nil)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                            DemoLog.write("after export: state=\(card.sketches.count) saved=\(block.card?.sketches.count ?? -1)")
                        }
                    }
                }
            }
            #endif
        }
        .onDisappear {
            #if DEBUG
            DemoLog.write("card disappear: state=\(card.sketches.count) saved=\(block.card?.sketches.count ?? -1)")
            #endif
        }
        .onChange(of: card) { _, new in
            guard loaded, new != block.card else { return }
            block.card = new
            onEdit()
        }
    }

    // MARK: parts

    private var menu: some View {
        Menu {
            Section {
                Button("Add Piece Row", systemImage: "plus") { card.pieces.addRow() }
                Button("Add Note", systemImage: "note.text.badge.plus") { card.notes.append(.init("Note")) }
            }
            if let blockMenu {
                Divider()
                blockMenu
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 18, height: 18)
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
    }

    private var header: some View {
        Group {
            if compact {
                // Narrow page: the sketch on top, then the details as one list.
                VStack(spacing: DS.Space.m) {
                    flatSketch
                    fieldColumn($card.leftFields)
                    fieldColumn($card.rightFields)
                }
            } else {
                HStack(alignment: .center, spacing: DS.Space.xl) {
                    fieldColumn($card.leftFields)
                    flatSketch
                    fieldColumn($card.rightFields)
                }
            }
        }
    }

    private func fieldColumn(_ fields: Binding<[PatternCard.Field]>) -> some View {
        VStack(spacing: 0) {
            ForEach(fields) { $field in
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                    Text(field.label).foregroundStyle(.secondary).fixedSize()
                    TextField("", text: $field.value).textFieldStyle(.plain)
                }
                .font(.toile(.callout))
                .padding(.vertical, DS.Space.s)
                .overlay(alignment: .bottom) { Divider() }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var flatSketch: some View {
        AddPictureMenu(multiple: false, onPick: { add($0, to: .flat) }) {
            Circle()
                .fill(.background)
                .overlay {
                    if let id = card.flatSketch, let url = url(for: id) {
                        FileImageView(url: url).padding(10).clipShape(Circle())
                    } else {
                        Text("Flat\nsketch")
                            .multilineTextAlignment(.center)
                            .font(.toile(.footnote))
                            .foregroundStyle(.secondary)
                    }
                }
                .overlay { Circle().strokeBorder(.quaternary) }
                .frame(width: 96, height: 96)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Add a flat sketch")
        .dropDestination(for: URL.self) { urls, _ in
            add(urls, to: .flat); return !urls.isEmpty
        }
        .contextMenu {
            if card.flatSketch != nil {
                Button("Remove Flat Sketch", systemImage: "trash", role: .destructive) { card.flatSketch = nil }
            }
        }
    }

    @ViewBuilder
    private func pair<A: View, B: View>(_ a: A, _ b: B) -> some View {
        if sideBySide {
            HStack(alignment: .top, spacing: DS.Space.l) { a; b }
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: DS.Space.l) { a; b }
        }
    }

    /// A boxed section with its title in a band across the top, as on the card.
    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.toile(.footnote))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Space.s)
                .background(.quaternary.opacity(0.5))
            Divider()
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control))
        .overlay { RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(.quaternary) }
        .frame(maxWidth: .infinity)
    }

    private var piecesTable: some View {
        VStack(spacing: 0) {
            pieceRow(cells: card.pieces.columns.map(\.title), header: true)
            ForEach($card.pieces.rows) { $row in
                Divider()
                HStack(spacing: 0) {
                    ForEach(card.pieces.columns.indices, id: \.self) { index in
                        if index > 0 { Divider() }
                        TextField("", text: Binding(
                            get: { index < row.cells.count ? row.cells[index] : "" },
                            set: { if index < row.cells.count { row.cells[index] = $0 } }))
                            .textFieldStyle(.plain)
                            .monospacedDigit()
                            .padding(.horizontal, DS.Space.s)
                            .padding(.vertical, 6)
                            .frame(width: columnWidth(index))
                            .frame(maxWidth: index == 0 ? .infinity : nil)
                    }
                }
                .font(.toile(.callout))
                .contextMenu {
                    Button("Insert Row Below", systemImage: "text.insert") { card.pieces.addRow(after: row.id) }
                    Button("Delete Row", systemImage: "trash", role: .destructive) { card.pieces.removeRow(row.id) }
                }
            }
            Divider()
            pieceRow(cells: ["Total"] + card.pieces.columns.indices.dropFirst().map { card.pieces.totalText(ofColumn: $0) },
                     header: false, bold: true)
        }
    }

    private func pieceRow(cells: [String], header: Bool, bold: Bool = false) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { index, text in
                if index > 0 { Divider() }
                Text(text)
                    .foregroundStyle(header ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .fontWeight(bold ? .semibold : nil)
                    .monospacedDigit()
                    .padding(.horizontal, DS.Space.s)
                    .padding(.vertical, 6)
                    .frame(width: columnWidth(index), alignment: .leading)
                    .frame(maxWidth: index == 0 ? .infinity : nil, alignment: .leading)
            }
        }
        .font(.toile(header ? .footnote : .callout))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func columnWidth(_ index: Int) -> CGFloat? { index == 0 ? nil : 72 }

    private var notesList: some View {
        VStack(spacing: 0) {
            ForEach($card.notes) { $note in
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                    Text(note.label).foregroundStyle(.secondary).fixedSize()
                    TextField("", text: $note.value, axis: .vertical).textFieldStyle(.plain)
                }
                .font(.toile(.callout))
                .padding(.horizontal, DS.Space.s)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { Divider() }
                .contextMenu {
                    Button("Delete Note", systemImage: "trash", role: .destructive) { card.notes.removeAll { $0.id == note.id } }
                }
            }
        }
    }

    /// A box of pictures you arrange yourself: drag one to move it, drag its
    /// corner to resize it. Click the empty part of the box to deselect.
    private func pictures(_ slot: Slot, _ ids: [UUID]) -> some View {
        Group {
            if ids.isEmpty {
                AddPictureMenu(multiple: true, onPick: { add($0, to: slot) }) {
                    VStack(spacing: DS.Space.s) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 24))
                        Text(slot == .sketches ? "Drop sketches here" : "Drop swatches here")
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 150)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                GeometryReader { geo in
                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { selectedPicture = nil }
                        ForEach(ids, id: \.self) { id in
                            if let url = url(for: id) {
                                PlacedPicture(url: url,
                                              placement: { aspect in
                                                  card.placement(for: id, in: ids, aspect: aspect,
                                                                 boxAspect: geo.size.width / max(geo.size.height, 1))
                                              },
                                              area: geo.size,
                                              isSelected: selectedPicture == id,
                                              onSelect: { selectedPicture = id },
                                              onPlace: { card.place(id, at: $0) },
                                              onRemove: { remove(id, from: slot) })
                            }
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        AddPictureMenu(multiple: true, onPick: { add($0, to: slot) }) {
                            Image(systemName: "plus").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(DS.Space.s)
                        .help("Add more")
                    }
                }
                .frame(minHeight: sideBySide ? 0 : 280)
                .clipped()
            }
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            add(urls, to: slot); return !urls.isEmpty
        }
    }

    // MARK: pictures

    private func url(for id: UUID) -> URL? {
        guard let asset = try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
        else { return nil }
        return library.url(forRelativePath: asset.relativePath)
    }

    /// Copies each picture into the library, like any import, so the card keeps it
    /// even if the original file is moved or deleted.
    private func add(_ urls: [URL], to slot: Slot) {
        var ids: [UUID] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let imported: LibraryStore.ImportedFile
            do { imported = try library.importFile(at: url) } catch {
                #if DEBUG
                DemoLog.write("import failed: \(error)")
                #endif
                continue
            }
            let asset = Asset(relativePath: imported.relativePath,
                              originalFilename: imported.originalFilename,
                              kind: .image,
                              contentType: imported.contentType,
                              byteSize: imported.byteSize)
            context.insert(asset)
            ids.append(asset.id)
        }
        switch slot {
        case .flat: if let first = ids.first { card.flatSketch = first }
        case .sketches: card.sketches += ids
        case .swatches: card.swatches += ids
        }
    }

    private func remove(_ id: UUID, from slot: Slot) {
        card.placements?[id.uuidString] = nil
        switch slot {
        case .flat: card.flatSketch = nil
        case .sketches: card.sketches.removeAll { $0 == id }
        case .swatches: card.swatches.removeAll { $0 == id }
        }
    }
}


/// One picture on a pattern card, where you put it. Drag it to move it; drag any
/// of its corners, or pinch on a trackpad, to make it bigger or smaller. It keeps
/// its own shape. Until you move it, it is fitted whole inside its box.
struct PlacedPicture: View {
    let url: URL
    /// Where it sits, given its shape (width over height).
    let placement: (Double) -> PatternCard.Placement
    /// The box it sits in.
    let area: CGSize
    let isSelected: Bool
    let onSelect: () -> Void
    let onPlace: (PatternCard.Placement) -> Void
    let onRemove: () -> Void

    @State private var image: PlatformImage?
    @State private var moving: CGSize = .zero
    /// A resize in progress: how many points wider, and from which corner.
    @State private var growing: CGFloat = 0
    @State private var corner: Corner = .bottomTrailing
    @State private var pinch: CGFloat = 1
    @State private var hovering = false

    enum Corner: CaseIterable { case topLeading, topTrailing, bottomLeading, bottomTrailing
        var alignment: Alignment {
            switch self {
            case .topLeading: .topLeading
            case .topTrailing: .topTrailing
            case .bottomLeading: .bottomLeading
            case .bottomTrailing: .bottomTrailing
            }
        }
        var isLeading: Bool { self == .topLeading || self == .bottomLeading }
        var isTop: Bool { self == .topLeading || self == .topTrailing }
    }

    private var aspect: CGFloat {
        guard let image else { return 1 }
        return image.size.width / max(image.size.height, 1)
    }

    /// The frame on screen, with any move, resize or pinch in progress applied. A
    /// corner resize keeps the opposite corner still.
    private var frame: CGRect {
        let p = placement(Double(aspect))
        let baseWidth = area.width * p.width
        let width = max(30, (baseWidth + growing) * pinch)
        let height = width / aspect
        var x = area.width * p.x + moving.width
        var y = area.height * p.y + moving.height
        let baseHeight = baseWidth / aspect
        if growing != 0 {
            if corner.isLeading { x -= width - baseWidth }
            if corner.isTop { y -= height - baseHeight }
        } else if pinch != 1 {
            // A pinch grows from the middle.
            x -= (width - baseWidth) / 2
            y -= (height - baseHeight) / 2
        }
        return CGRect(x: x, y: y, width: width, height: height)
    }

    var body: some View {
        let rect = frame
        Group {
            if let image {
                Image(platformImage: image).resizable().scaledToFit()
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .overlay {
            if isSelected || hovering {
                Rectangle().strokeBorder(Color.accentColor, lineWidth: isSelected ? 1.5 : 1)
            }
        }
        .overlay {
            if isSelected || hovering {
                ForEach(Corner.allCases, id: \.self) { c in
                    handle(c).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: c.alignment)
                }
            }
        }
        .contentShape(Rectangle())
        .offset(x: rect.minX, y: rect.minY)
        .onHover { hovering = $0 }
        .onTapGesture(perform: onSelect)
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    onSelect()
                    moving = value.translation
                }
                .onEnded { _ in commit() }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    onSelect()
                    pinch = value.magnification
                }
                .onEnded { _ in commit() }
        )
        .contextMenu {
            Button("Fit in Box", systemImage: "arrow.up.left.and.arrow.down.right") {
                // Forget the saved spot, so it is fitted again.
                onPlace(PatternCard.fitted(aspect: Double(aspect),
                                           boxAspect: area.width / max(area.height, 1),
                                           in: (0, 0, 1, 1)))
            }
            Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
        }
        .task(id: url) {
            if let data = try? Data(contentsOf: url) { image = PlatformImage(data: data) }
        }
    }

    /// Saves whatever the gesture did as the picture's new spot.
    private func commit() {
        let rect = frame
        moving = .zero
        growing = 0
        pinch = 1
        let w = max(area.width, 1), h = max(area.height, 1)
        var p = PatternCard.Placement(x: rect.minX / w, y: rect.minY / h, width: rect.width / w)
        // Never lost: some of it always stays inside the box to grab again.
        p.width = min(max(p.width, 0.08), 3)
        p.x = min(max(p.x, -p.width + 0.08), 0.92)
        p.y = min(max(p.y, -0.5), 0.92)
        onPlace(p)
    }

    /// A corner to drag. Dragging outward makes the picture bigger.
    private func handle(_ c: Corner) -> some View {
        Circle()
            .fill(Color.accentColor)
            .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }
            .frame(width: 12, height: 12)
            .padding(-6)
            .contentShape(Rectangle().inset(by: -6))
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        onSelect()
                        corner = c
                        let dx = c.isLeading ? -value.translation.width : value.translation.width
                        let dy = (c.isTop ? -value.translation.height : value.translation.height) * aspect
                        // Whichever way the hand moved more decides.
                        growing = abs(dx) > abs(dy) ? dx : dy
                    }
                    .onEnded { _ in commit() }
            )
            #if os(macOS)
            .onHover { inside in
                if inside {
                    let position: NSCursor.FrameResizePosition = switch c {
                    case .topLeading: .topLeft
                    case .topTrailing: .topRight
                    case .bottomLeading: .bottomLeft
                    case .bottomTrailing: .bottomRight
                    }
                    NSCursor.frameResize(position: position, directions: .all).push()
                } else {
                    NSCursor.pop()
                }
            }
            #endif
    }
}


// MARK: - adding a picture

/// The one way to add a picture anywhere in Toile: a menu with Photo Library and
/// Choose File. Each menu keeps its own pickers, so it always knows where the
/// picture goes. (A picker's "is showing" switch is turned off before its result
/// arrives, so a slot remembered there is already gone by then.) Photos are written
/// to a temporary file and go through the same import as files, so they land in
/// Originals, sync and export like any other picture.
struct AddPictureMenu<Label: View>: View {
    let multiple: Bool
    let onPick: ([URL]) -> Void
    @ViewBuilder let label: () -> Label

    @State private var choosingFile = false
    @State private var choosingPhoto = false
    @State private var photos: [PhotosPickerItem] = []

    var body: some View {
        Menu {
            Button("Photo Library", systemImage: "photo.on.rectangle") { choosingPhoto = true }
            Button("Choose File\u{2026}", systemImage: "folder") { choosingFile = true }
        } label: {
            label()
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .photosPicker(isPresented: $choosingPhoto, selection: $photos,
                      maxSelectionCount: multiple ? nil : 1, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            Task { @MainActor in
                var urls: [URL] = []
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let url = FileManager.default.temporaryDirectory
                        .appendingPathComponent("Photo-\(UUID().uuidString.prefix(8)).\(ext)")
                    if (try? data.write(to: url)) != nil { urls.append(url) }
                }
                guard !urls.isEmpty else { return }
                onPick(urls)
                // The import copied them into Originals; the temporary files can go.
                for url in urls { try? FileManager.default.removeItem(at: url) }
            }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.image],
                      allowsMultipleSelection: multiple) { result in
            if case .success(let urls) = result, !urls.isEmpty { onPick(urls) }
        }
    }
}

// MARK: - a collection's looks

/// A board of looks for a collection: each look's picture, name, stage and notes,
/// laid out as a grid of cards, with how many looks are at each stage at the top.
struct LooksBoardView: View {
    @Bindable var block: Block
    let library: LibraryStore
    var blockMenu: AnyView? = nil
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.isCompactWidth) private var compact
    /// Edited here and written back, so typing a note does not re-encode on every key
    /// from scratch.
    @State private var board = LooksBoard()
    @State private var loaded = false

    private var columns: [GridItem] {
        // Top-aligned, so cards of different heights in one row start level.
        compact ? [GridItem(.flexible(), spacing: DS.Space.m, alignment: .top),
                   GridItem(.flexible(), spacing: DS.Space.m, alignment: .top)]
                : [GridItem(.adaptive(minimum: 170), spacing: DS.Space.m, alignment: .top)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            header
            Text(board.summary)
                .font(.toile(.footnote))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, alignment: .leading, spacing: DS.Space.m) {
                ForEach(Array(board.looks.enumerated()), id: \.element.id) { index, look in
                    card(look, isFirst: index == 0, isLast: index == board.looks.count - 1)
                }
            }
            Button { board.addLook() } label: {
                Label("Add Look", systemImage: "plus")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .onAppear {
            board = block.looks ?? LooksBoard(emptyLooks: 6)
            loaded = true
        }
        .onChange(of: board) { _, new in
            guard loaded, new != block.looks else { return }
            block.looks = new
            onEdit()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.grid.2x2").foregroundStyle(.secondary)
            Text("Looks").font(.toile(.headline))
            Spacer()
            Menu {
                Section {
                    Button("Add Look", systemImage: "plus") { board.addLook() }
                }
                if let blockMenu {
                    Divider()
                    blockMenu
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 18, height: 18)
                    #if os(iOS)
                    .foregroundStyle(Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    #endif
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
    }

    private func binding(_ id: UUID) -> Binding<LooksBoard.Look> {
        Binding(get: { board.looks.first { $0.id == id } ?? LooksBoard.Look(name: "") },
                set: { new in
                    if let i = board.looks.firstIndex(where: { $0.id == id }) { board.looks[i] = new }
                })
    }

    private func card(_ look: LooksBoard.Look, isFirst: Bool, isLast: Bool) -> some View {
        let item = binding(look.id)
        return VStack(alignment: .leading, spacing: 8) {
            picture(look)
            HStack(spacing: 4) {
                TextField("Name", text: item.name)
                    .textFieldStyle(.plain)
                    .font(.toile(.subheadline).weight(.semibold))
                Menu {
                    Button("Move Earlier", systemImage: "arrow.left") { board.move(look.id, by: -1) }.disabled(isFirst)
                    Button("Move Later", systemImage: "arrow.right") { board.move(look.id, by: 1) }.disabled(isLast)
                    Button("Duplicate Look", systemImage: "plus.square.on.square") { board.duplicate(look.id) }
                    if look.pictureAssetID != nil {
                        Button("Remove Picture", systemImage: "photo.badge.minus") { item.wrappedValue.pictureAssetID = nil }
                    }
                    Divider()
                    Button("Delete Look", systemImage: "trash", role: .destructive) { board.delete(look.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Color.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .menuIndicator(.hidden)
                .fixedSize()
            }
            stageChip(item)
            TextField("Notes", text: item.notes, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.toile(.footnote))
                .foregroundStyle(.secondary)
                .lineLimit(1...4)
        }
        .padding(10)
        // The board itself is a card, so each look takes the page tone to stand apart.
        .background(DS.Palette.background, in: RoundedRectangle(cornerRadius: DS.Radius.card))
    }

    private func stageColor(_ stage: LooksBoard.Stage) -> Color {
        let (r, g, b) = stage.rgb
        return Color(red: r, green: g, blue: b)
    }

    /// A tap shows every stage; the one in force is ticked.
    private func stageChip(_ item: Binding<LooksBoard.Look>) -> some View {
        let stage = item.wrappedValue.stage
        return Menu {
            ForEach(LooksBoard.Stage.allCases) { choice in
                Button { item.wrappedValue.stage = choice } label: {
                    Label(choice.title, systemImage: choice == stage ? "checkmark" : choice.symbol)
                }
            }
        } label: {
            Label(stage.title, systemImage: stage.symbol)
                .font(.toile(.caption).weight(.medium))
                .foregroundStyle(stageColor(stage))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(stageColor(stage).opacity(0.15), in: Capsule())
        }
        .menuIndicator(.hidden)
        .fixedSize()
    }

    @ViewBuilder
    private func picture(_ look: LooksBoard.Look) -> some View {
        if let id = look.pictureAssetID, let url = url(for: id) {
            FileImageView(url: url)
                .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            AddPictureMenu(multiple: false, onPick: { add($0, to: look.id) }) {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .frame(height: 140)
                    .overlay {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.secondary)
                    }
                    .contentShape(Rectangle())
            }
        }
    }

    private func url(for id: UUID) -> URL? {
        guard let asset = try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
        else { return nil }
        return library.url(forRelativePath: asset.relativePath)
    }

    /// Copied into the library like any import, so the look keeps its picture even
    /// if the original is moved or deleted.
    private func add(_ urls: [URL], to lookID: UUID) {
        guard let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let imported = try? library.importFile(at: url) else { return }
        let asset = Asset(relativePath: imported.relativePath,
                          originalFilename: imported.originalFilename,
                          kind: .image,
                          contentType: imported.contentType,
                          byteSize: imported.byteSize)
        context.insert(asset)
        if let i = board.looks.firstIndex(where: { $0.id == lookID }) {
            board.looks[i].pictureAssetID = asset.id
        }
    }
}

// MARK: - Timeline

/// A collection's steps counted back from one deadline. Set the deadline and every
/// step gets a date and a countdown; tap a date to fix it by hand, and the steps
/// around it spread themselves again.
struct TimelineBlockView: View {
    @Bindable var block: Block
    var blockMenu: AnyView? = nil
    let onEdit: () -> Void

    @Environment(\.isCompactWidth) private var compact
    /// Edited here and written back, as the looks board does.
    @State private var plan = CollectionTimeline.standard()
    @State private var loaded = false
    /// The step whose date is being picked.
    @State private var pickingDateFor: UUID?
    /// The set last switched to: new timelines start on it.
    @AppStorage(TimelineDefaults.key) private var lastSet: String = CollectionTimeline.StandardSet.runway.rawValue

    var body: some View {
        let dates = plan.dueDates()
        VStack(alignment: .leading, spacing: DS.Space.m) {
            header
            setSwitch
            deadlineRow
            VStack(spacing: 0) {
                ForEach(Array(plan.steps.enumerated()), id: \.element.id) { index, step in
                    if index > 0 { Divider() }
                    row(step, due: dates[step.id], isFirst: index == 0, isLast: index == plan.steps.count - 1)
                }
            }
            Button { plan.addStep() } label: { Label("Add Step", systemImage: "plus") }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(DS.Space.l)
        .background(DS.Palette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .onAppear {
            plan = block.timeline ?? .standard()
            loaded = true
        }
        .onChange(of: plan) { _, new in
            guard loaded, new != block.timeline else { return }
            block.timeline = new
            onEdit()
        }
        .sheet(isPresented: Binding(get: { pickingDateFor != nil },
                                    set: { if !$0 { pickingDateFor = nil } })) {
            if let id = pickingDateFor {
                StepDateSheet(title: plan.steps.first { $0.id == id }?.title ?? "Step",
                              date: plan.dueDates()[id] ?? plan.deadline ?? Date(),
                              isManual: plan.steps.first { $0.id == id }?.manualDate != nil,
                              onSet: { date in update(id) { $0.manualDate = date } },
                              onAuto: { update(id) { $0.manualDate = nil } })
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "calendar").foregroundStyle(.secondary)
            Text("Timeline").font(.toile(.headline))
            Spacer()
            Menu {
                Button("Add Step", systemImage: "plus") { plan.addStep() }
                if let blockMenu {
                    Divider()
                    blockMenu
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 18, height: 18)
                    #if os(iOS)
                    .foregroundStyle(Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    #endif
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
    }

    /// Runway or Brand. Each keeps its own steps, so switching loses nothing.
    private var setSwitch: some View {
        Picker("Steps", selection: Binding(get: { plan.showing }, set: { set in
            plan.showing = set
            lastSet = set.rawValue
        })) {
            ForEach(CollectionTimeline.StandardSet.allCases) { set in
                Text(set.shortTitle).tag(set)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("Runway: you make the garments. Brand: a factory produces them.")
    }

    /// The final deadline, and how long is left until it.
    private var deadlineRow: some View {
        HStack(spacing: DS.Space.s) {
            if let deadline = plan.deadline {
                DatePicker("Deadline", selection: Binding(get: { deadline },
                                                          set: { plan.deadline = $0 }),
                           displayedComponents: .date)
                    .font(.toile(.body))
                    .fixedSize()
                let days = CollectionTimeline.daysLeft(until: deadline)
                Text(CollectionTimeline.daysText(days))
                    .font(.toile(.subheadline).bold())
                    .foregroundStyle(days < 0 ? Color.red : Color.accentColor)
                Spacer(minLength: 0)
                Button("Clear", systemImage: "xmark.circle.fill") { plan.deadline = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .help("Remove the deadline")
            } else {
                Button {
                    // A starting guess: three months out, easy to change.
                    plan.deadline = Calendar.current.date(byAdding: .month, value: 3, to: Date())
                } label: {
                    Label("Set Final Deadline", systemImage: "flag.checkered")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                Text("Every step then gets its date.")
                    .font(.toile(.footnote)).foregroundStyle(.secondary)
            }
        }
    }

    private func update(_ id: UUID, _ change: (inout CollectionTimeline.Step) -> Void) {
        guard let i = plan.steps.firstIndex(where: { $0.id == id }) else { return }
        change(&plan.steps[i])
    }

    private func row(_ step: CollectionTimeline.Step, due: Date?, isFirst: Bool, isLast: Bool) -> some View {
        let title = Binding(get: { plan.steps.first { $0.id == step.id }?.title ?? "" },
                            set: { text in update(step.id) { $0.title = text } })
        let days = due.map { CollectionTimeline.daysLeft(until: $0) }
        let late = !step.done && (days ?? 0) < 0

        let dateButton = Button {
            pickingDateFor = step.id
        } label: {
            HStack(spacing: 3) {
                if step.manualDate != nil { Image(systemName: "pin.fill").font(.system(size: 9)) }
                Text(due.map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? "No date")
            }
            .font(.toile(.subheadline))
            .foregroundStyle(due == nil ? Color.secondary : Color.primary)
        }
        .buttonStyle(.plain)
        .help(step.manualDate != nil ? "Set by hand. Tap to change." : "Worked out from the deadline. Tap to set by hand.")

        let status = Text(plan.status(of: step))
            .font(.toile(.footnote).bold())
            .foregroundStyle(step.done ? Color.green : late ? Color.red : Color.secondary)

        let menu = Menu {
            if step.manualDate != nil {
                Button("Reset to Auto", systemImage: "wand.and.stars") { update(step.id) { $0.manualDate = nil } }
            }
            Button("Move Up", systemImage: "arrow.up") { plan.move(step.id, by: -1) }.disabled(isFirst)
            Button("Move Down", systemImage: "arrow.down") { plan.move(step.id, by: 1) }.disabled(isLast)
            Button("Insert Step Below", systemImage: "plus") { plan.insertStep(after: step.id) }
            Divider()
            Button("Delete Step", systemImage: "trash", role: .destructive) { plan.delete(step.id) }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(Color.secondary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()

        return HStack(alignment: compact ? .top : .center, spacing: 10) {
            Button { update(step.id) { $0.done.toggle() } } label: {
                Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(step.done ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step.done ? "Mark as not done" : "Mark as done")
            if compact {
                // Narrow screens: the date and countdown under the name, never cut off.
                VStack(alignment: .leading, spacing: 3) {
                    TextField("Step", text: title)
                        .textFieldStyle(.plain)
                        .font(.toile(.body))
                        .strikethrough(step.done, color: .secondary)
                    HStack(spacing: 8) { dateButton; status }
                }
            } else {
                TextField("Step", text: title)
                    .textFieldStyle(.plain)
                    .font(.toile(.body))
                    .strikethrough(step.done, color: .secondary)
                dateButton.frame(minWidth: 70, alignment: .trailing)
                status.frame(minWidth: 96, alignment: .trailing)
            }
            Spacer(minLength: 0)
            menu
        }
        .padding(.vertical, 8)
    }
}

/// Picking one step's date by hand, with the way back to the worked-out one.
private struct StepDateSheet: View {
    let title: String
    @State var date: Date
    let isManual: Bool
    let onSet: (Date) -> Void
    let onAuto: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(title: String, date: Date, isManual: Bool, onSet: @escaping (Date) -> Void, onAuto: @escaping () -> Void) {
        self.title = title
        _date = State(initialValue: date)
        self.isManual = isManual
        self.onSet = onSet
        self.onAuto = onAuto
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.Space.m) {
                DatePicker(title, selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                if isManual {
                    Button("Reset to Auto", systemImage: "wand.and.stars") { onAuto(); dismiss() }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") { onSet(date); dismiss() }.bold()
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #else
        .frame(minWidth: 340, minHeight: 420)
        #endif
    }
}
