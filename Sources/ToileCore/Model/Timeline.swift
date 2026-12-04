import Foundation

/// A collection's steps from research to photoshoot, counted back from one final
/// deadline. Each step gets a share of the time by its weight (toiles take longer
/// than research); a date set by hand stays put and the others spread around it.
public struct CollectionTimeline: Codable, Equatable, Sendable {

    public struct Step: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID = UUID()
        public var title: String
        /// How much of the time this step gets, relative to the others.
        public var weight: Double
        /// A due date chosen by hand. Nil means worked out from the deadline.
        public var manualDate: Date?
        public var done: Bool = false

        public init(_ title: String, weight: Double = 1, manualDate: Date? = nil, done: Bool = false) {
            self.title = title
            self.weight = weight
            self.manualDate = manualDate
            self.done = done
        }
    }

    /// When the plan began: the time before the first step starts here.
    public var start: Date
    /// Shared by both sets of steps.
    public var deadline: Date?
    /// Which set is showing. Both are kept, each with its own edits, ticks and
    /// hand-set dates, so switching back and forth never loses anything.
    public var showing: StandardSet
    public var runwaySteps: [Step]
    public var brandSteps: [Step]

    /// The steps of the set that is showing. Editing them edits that set only.
    public var steps: [Step] {
        get { showing == .runway ? runwaySteps : brandSteps }
        set {
            if showing == .runway { runwaySteps = newValue } else { brandSteps = newValue }
        }
    }

    /// `steps` become the showing set; the other set starts from its standard steps.
    public init(start: Date = Date(), deadline: Date? = nil, steps: [Step],
                showing: StandardSet = .runway) {
        self.start = start
        self.deadline = deadline
        self.showing = showing
        self.runwaySteps = showing == .runway ? steps : StandardSet.runway.steps
        self.brandSteps = showing == .production ? steps : StandardSet.production.steps
    }

    // A timeline saved before there were two sets had one `steps` list: it reads
    // back as the Runway set, with the Brand set at its standard steps.
    private enum CodingKeys: String, CodingKey {
        case start, deadline, showing, runwaySteps, brandSteps, steps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decode(Date.self, forKey: .start)
        deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        showing = try c.decodeIfPresent(StandardSet.self, forKey: .showing) ?? .runway
        if let runway = try c.decodeIfPresent([Step].self, forKey: .runwaySteps) {
            runwaySteps = runway
            brandSteps = try c.decodeIfPresent([Step].self, forKey: .brandSteps) ?? StandardSet.production.steps
        } else {
            runwaySteps = try c.decodeIfPresent([Step].self, forKey: .steps) ?? StandardSet.runway.steps
            brandSteps = StandardSet.production.steps
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(start, forKey: .start)
        try c.encodeIfPresent(deadline, forKey: .deadline)
        try c.encode(showing, forKey: .showing)
        try c.encode(runwaySteps, forKey: .runwaySteps)
        try c.encode(brandSteps, forKey: .brandSteps)
    }

    /// Ready-made lists of steps, each weighted by how long that stage usually takes.
    public enum StandardSet: String, Codable, CaseIterable, Identifiable, Sendable {
        /// A runway or student collection: you make the garments yourself.
        case runway
        /// A brand collection made by a factory: weights are the midpoints, in
        /// weeks, of the usual industry ranges for each stage.
        case production

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .runway: return "Runway / Student Collection"
            case .production: return "Brand / Production"
            }
        }
        /// The short name on the switch.
        public var shortTitle: String {
            switch self {
            case .runway: return "Runway"
            case .production: return "Brand"
            }
        }
        public var steps: [Step] {
            switch self {
            case .runway:
                return [Step("Research & concept", weight: 3), Step("Sketches & line-up", weight: 3),
                        Step("Fabric sourcing", weight: 2), Step("Patterns & toiles (with fittings)", weight: 5),
                        Step("Final garments", weight: 5), Step("Styling & photoshoot", weight: 1)]
            case .production:
                return [Step("Concept & range plan", weight: 4.5), Step("Design & tech packs", weight: 6),
                        Step("Fabric & trim sourcing", weight: 9), Step("Sampling & fit approval", weight: 12),
                        Step("Costing", weight: 3), Step("Production", weight: 9)]
            }
        }
    }

    /// A new timeline showing one set; both sets start from their standard steps.
    /// Without a set named, it shows whichever set was last switched to.
    public static func standard(_ set: StandardSet? = nil, start: Date = Date()) -> CollectionTimeline {
        let shown = set ?? TimelineDefaults.lastSet
        return CollectionTimeline(start: start, steps: shown.steps, showing: shown)
    }

    // MARK: scheduling

    /// Each step's due date: the end of its phase. A manual date is kept as it is.
    /// Between two fixed points (the start, a manual step, the deadline) the time is
    /// split among the steps by weight. With no deadline, only manual steps have dates.
    public func dueDates() -> [UUID: Date] {
        var result: [UUID: Date] = [:]
        var anchor = start
        var run: [Step] = []

        func spread(_ steps: [Step], from a: Date, to b: Date) {
            let total = steps.reduce(0) { $0 + max($1.weight, 0.0001) }
            let span = b.timeIntervalSince(a)
            var used = 0.0
            for step in steps {
                used += max(step.weight, 0.0001)
                result[step.id] = a.addingTimeInterval(span * used / total)
            }
        }

        for step in steps {
            if let fixed = step.manualDate {
                // The run before it shares the time up to this date, together with
                // this step's own phase, which ends on the date it was given.
                spread(run + [step], from: anchor, to: fixed)
                result[step.id] = fixed
                anchor = fixed
                run = []
            } else {
                run.append(step)
            }
        }
        if !run.isEmpty, let deadline {
            spread(run, from: anchor, to: deadline)
        }
        return result
    }

    /// Whole calendar days from `today` to `date`: 0 is today, negative is late.
    public static func daysLeft(until date: Date, from today: Date = Date(),
                                calendar: Calendar = .current) -> Int {
        let a = calendar.startOfDay(for: today)
        let b = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// "Today", "1 day left", "12 days left", "3 days late".
    public static func daysText(_ days: Int) -> String {
        switch days {
        case 0: return "Today"
        case 1: return "1 day left"
        case -1: return "1 day late"
        case let d where d > 1: return "\(d) days left"
        default: return "\(-days) days late"
        }
    }

    /// How a step reads now: "Done", its countdown, or "Set a deadline".
    public func status(of step: Step, today: Date = Date()) -> String {
        if step.done { return "Done" }
        guard let due = dueDates()[step.id] else { return "Set a deadline" }
        return Self.daysText(Self.daysLeft(until: due, from: today))
    }

    // MARK: editing

    public mutating func addStep() { steps.append(Step("New step")) }

    public mutating func insertStep(after id: UUID) {
        let i = (steps.firstIndex { $0.id == id } ?? steps.count - 1) + 1
        steps.insert(Step("New step"), at: i)
    }

    public mutating func move(_ id: UUID, by offset: Int) {
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard steps.indices.contains(j) else { return }
        steps.swapAt(i, j)
    }

    public mutating func delete(_ id: UUID) { steps.removeAll { $0.id == id } }

    /// One line per step, for copying into other apps and for search.
    public func plainText(today: Date = Date()) -> String {
        let dates = dueDates()
        var lines: [String] = []
        if let deadline {
            lines.append("Deadline: \(deadline.formatted(date: .abbreviated, time: .omitted))")
        }
        for step in steps {
            let due = dates[step.id].map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—"
            lines.append("\(step.title): \(due) (\(status(of: step, today: today)))")
        }
        return lines.joined(separator: "\n")
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
    public static func decode(_ data: Data) -> CollectionTimeline? {
        try? JSONDecoder().decode(CollectionTimeline.self, from: data)
    }
}


/// The set a new Timeline shows: whichever one was last switched to, on this device.
public enum TimelineDefaults {
    public static let key = "timeline.lastSet"
    /// Where the choice is kept. Tests swap in their own store.
    nonisolated(unsafe) public static var store: UserDefaults = .standard

    public static var lastSet: CollectionTimeline.StandardSet {
        get { store.string(forKey: key).flatMap(CollectionTimeline.StandardSet.init(rawValue:)) ?? .runway }
        set { store.set(newValue.rawValue, forKey: key) }
    }
}
