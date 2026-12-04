import SwiftUI
import SwiftData

// MARK: - the steps, ticked off one by one

/// A garment's steps as a checklist, the way Reminders shows one: tap the circle to
/// tick a step, tap the words to change them. The same view sits in the Sewing
/// section and inside a handout, so a tick in one place shows in the other.
public struct SewingStepsList: View {
    @Bindable var order: SewingOrder
    /// Show the circles. An order of your own (a template) has nothing to tick.
    var showsTicks: Bool

    public init(order: SewingOrder) {
        self.order = order
        self.showsTicks = !order.isTemplate
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let steps = order.steps
            let next = order.nextStep?.id
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 { Divider().padding(.leading, showsTicks ? 40 : 28) }
                row(step, number: index + 1, isNext: step.id == next, isFirst: index == 0,
                    isLast: index == steps.count - 1)
            }
            Button {
                var all = order.steps
                all.append(SewingStep(""))
                order.steps = all
            } label: {
                Label("Add Step", systemImage: "plus")
                    .font(.toile(.body))
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        }
    }

    private func row(_ step: SewingStep, number: Int, isNext: Bool, isFirst: Bool, isLast: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if showsTicks {
                Button { update(step.id) { $0.done.toggle() } } label: {
                    Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 21))
                        .foregroundStyle(step.done ? Color.accentColor : Color.secondary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(step.done ? "Mark as not done" : "Mark as done")
                .frame(width: 30)
            }
            Text("\(number)")
                .font(.toile(.footnote).monospacedDigit())
                .foregroundStyle(Color.secondary)
                .frame(minWidth: 18, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                TextField("Step", text: binding(step.id, \.title), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.toile(.body).weight(isNext ? .semibold : .regular))
                    .strikethrough(step.done, color: .secondary)
                    .foregroundStyle(step.done ? Color.secondary : Color.primary)
                TextField("Note", text: Binding(
                    get: { order.steps.first { $0.id == step.id }?.note ?? "" },
                    set: { text in update(step.id) { $0.note = text.isEmpty ? nil : text } }
                ), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.toile(.footnote))
                    .foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 0)
            if isNext && showsTicks {
                Text("Next")
                    .font(.toile(.caption).bold())
                    .foregroundStyle(Color.accentColor)
            }
            Menu {
                Button("Move Up", systemImage: "arrow.up") { move(step.id, by: -1) }.disabled(isFirst)
                Button("Move Down", systemImage: "arrow.down") { move(step.id, by: 1) }.disabled(isLast)
                Button("Insert Step Below", systemImage: "plus") { insert(after: step.id) }
                Divider()
                Button("Delete Step", systemImage: "trash", role: .destructive) { delete(step.id) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .foregroundStyle(Color.secondary)
            .fixedSize()
        }
        .padding(.vertical, 8)
    }

    // Every change reads the list fresh and writes it back whole, so two places
    // showing the same garment never overwrite each other with a stale copy.
    private func update(_ id: UUID, _ change: (inout SewingStep) -> Void) {
        var all = order.steps
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        change(&all[i])
        order.steps = all
    }

    private func binding(_ id: UUID, _ key: WritableKeyPath<SewingStep, String>) -> Binding<String> {
        Binding(get: { order.steps.first { $0.id == id }?[keyPath: key] ?? "" },
                set: { value in update(id) { $0[keyPath: key] = value } })
    }

    private func move(_ id: UUID, by offset: Int) {
        var all = order.steps
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard all.indices.contains(j) else { return }
        all.swapAt(i, j)
        order.steps = all
    }

    private func insert(after id: UUID) {
        var all = order.steps
        let i = (all.firstIndex(where: { $0.id == id }) ?? all.count - 1) + 1
        all.insert(SewingStep(""), at: i)
        order.steps = all
    }

    private func delete(_ id: UUID) {
        order.steps = order.steps.filter { $0.id != id }
    }
}

// MARK: - progress

/// "6 of 15 done" with a bar under it.
public struct SewingProgress: View {
    let order: SewingOrder
    public init(order: SewingOrder) { self.order = order }
    public var body: some View {
        let steps = order.steps
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: Double(steps.filter(\.done).count), total: Double(max(steps.count, 1)))
                .tint(Color.accentColor)
            Text(order.progressText)
                .font(.toile(.footnote))
                .foregroundStyle(Color.secondary)
        }
    }
}

// MARK: - a whole garment, on its own page

/// A garment in the Sewing section: its name, how far along it is, and the steps.
public struct SewingOrderView: View {
    @Bindable var order: SewingOrder
    @Environment(\.modelContext) private var context
    @State private var savingAsOrder = false
    @State private var orderName = ""

    public init(order: SewingOrder) { self.order = order }

    public var body: some View {
        PageColumn {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: 10) {
                    Image(systemName: order.symbol)
                        .font(.system(size: 22))
                        .foregroundStyle(Color.accentColor)
                    TextField("Name", text: $order.name)
                        .textFieldStyle(.plain)
                        .font(.toile(.title).bold())
                }
                if !order.isTemplate && !order.garment.isEmpty && order.garment != order.name {
                    Text(order.garment).font(.toile(.subheadline)).foregroundStyle(Color.secondary)
                }
                if order.isTemplate {
                    TextField("Garment, e.g. Pants", text: $order.garment)
                        .textFieldStyle(.plain)
                        .font(.toile(.subheadline))
                        .foregroundStyle(Color.secondary)
                    Text("Your own sewing order. Write the steps in the order you sew them; start a garment from it with ⋯ ▸ Start a Garment, or with + in the Sewing list.")
                        .font(.toile(.footnote)).foregroundStyle(Color.secondary)
                } else {
                    SewingProgress(order: order).padding(.top, 4)
                }
            }
            SewingStepsList(order: order)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    SewingOrderMenu(order: order, onSaveAsOrder: {
                        orderName = order.garment.isEmpty ? order.name : "My \(order.garment.lowercased())"
                        savingAsOrder = true
                    })
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .menuIndicator(.hidden)
            }
        }
        .alert("Save as My Order", isPresented: $savingAsOrder) {
            TextField("Name", text: $orderName)
            Button("Cancel", role: .cancel) { }
            Button("Save") {
                let name = orderName.trimmingCharacters(in: .whitespacesAndNewlines)
                context.insert(order.savedAsOrder(named: name.isEmpty ? order.name : name))
            }
        } message: {
            Text("These steps, in this order, become a starting point for new garments.")
        }
    }
}

/// What can be done to a whole garment, the same from its page, its row and its
/// handout block.
public struct SewingOrderMenu: View {
    let order: SewingOrder
    let onSaveAsOrder: () -> Void
    public init(order: SewingOrder, onSaveAsOrder: @escaping () -> Void) {
        self.order = order
        self.onSaveAsOrder = onSaveAsOrder
    }
    @Environment(\.modelContext) private var context

    public var body: some View {
        if order.isTemplate {
            // An order of your own: start sewing from it right where you wrote it.
            Button("Start a Garment", systemImage: "scissors") {
                context.insert(order.startGarment())
            }
        }
        if !order.isTemplate {
            Button("Save as My Order\u{2026}", systemImage: "square.and.arrow.down") { onSaveAsOrder() }
            Button("Untick All Steps", systemImage: "arrow.counterclockwise") {
                order.steps = order.steps.map { var s = $0; s.done = false; return s }
            }
            .disabled(order.doneCount == 0)
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) { order.moveToTrash() }
    }
}

// MARK: - choosing what to sew

/// The orders to start a garment from: the ones that come with Toile, then your own.
public struct SewingStartItems: View {
    let mine: [SewingOrder]
    let start: (SewingOrder) -> Void
    public init(mine: [SewingOrder], start: @escaping (SewingOrder) -> Void) {
        self.mine = mine
        self.start = start
    }
    public var body: some View {
        Section("Standard orders") {
            ForEach(BuiltInSewingOrder.all) { built in
                Button(built.garment, systemImage: built.symbol) { start(built.start()) }
            }
        }
        if !mine.isEmpty {
            Section("My orders") {
                ForEach(mine, id: \.id) { own in
                    Button(own.name, systemImage: own.symbol) { start(own.startGarment()) }
                }
            }
        }
    }
}

// MARK: - inside a handout

/// A sewing order on a handout page. The garment itself lives in the Sewing
/// section; this block shows it, so ticking a step here ticks it there too.
public struct SewingBlockView: View {
    @Bindable var block: Block
    let blockMenu: AnyView
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \SewingOrder.updatedAt, order: .reverse) private var orders: [SewingOrder]

    public init(block: Block, blockMenu: AnyView, onEdit: @escaping () -> Void) {
        self.block = block
        self.blockMenu = blockMenu
        self.onEdit = onEdit
    }

    private var order: SewingOrder? {
        guard let id = block.sewingID else { return nil }
        return orders.first { $0.id == id }
    }
    private var mine: [SewingOrder] { orders.filter { $0.isTemplate && $0.deletedAt == nil } }
    private var inProgress: [SewingOrder] {
        orders.filter { !$0.isTemplate && $0.deletedAt == nil && !$0.isFinished }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: 8) {
                Image(systemName: order?.symbol ?? "scissors").foregroundStyle(Color.accentColor)
                if let order {
                    TextField("Name", text: Binding(get: { order.name }, set: { order.name = $0 }))
                        .textFieldStyle(.plain)
                        .font(.toile(.headline))
                } else {
                    Text("Sewing order").font(.toile(.headline))
                }
                Spacer()
                Menu {
                    if order != nil {
                        Menu("Change Garment", systemImage: "arrow.triangle.2.circlepath") { choices }
                        Divider()
                    }
                    blockMenu
                } label: {
                    Image(systemName: "ellipsis").frame(width: 18, height: 18)
                }
                .menuIndicator(.hidden)
                .fixedSize()
            }
            if let order, order.deletedAt == nil {
                SewingProgress(order: order)
                SewingStepsList(order: order)
            } else if order != nil {
                Text("This garment is in the Trash. Put it back from the Trash to see its steps here.")
                    .font(.toile(.footnote)).foregroundStyle(Color.secondary)
            } else {
                Menu {
                    choices
                } label: {
                    Label("Choose a Garment", systemImage: "scissors")
                        .font(.toile(.body))
                }
                .fixedSize()
                Text("Pick a standard order to start a new garment, or show one you are already sewing.")
                    .font(.toile(.footnote)).foregroundStyle(Color.secondary)
            }
        }
        .padding(DS.Space.m)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: DS.Radius.card))
    }

    @ViewBuilder private var choices: some View {
        SewingStartItems(mine: mine) { new in
            context.insert(new)
            block.sewingID = new.id
            onEdit()
        }
        if !inProgress.isEmpty {
            Section("Already sewing") {
                ForEach(inProgress, id: \.id) { garment in
                    Button(garment.name, systemImage: garment.symbol) {
                        block.sewingID = garment.id
                        onEdit()
                    }
                }
            }
        }
    }
}
