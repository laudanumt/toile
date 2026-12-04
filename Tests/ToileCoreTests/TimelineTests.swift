import XCTest
@testable import ToileCore

final class TimelineTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func day(_ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: d, hour: 12))! }

    func testEvenSplit() {
        var t = CollectionTimeline(start: day(1), deadline: day(31),
                                   steps: [.init("A"), .init("B"), .init("C")])
        let d = t.dueDates()
        XCTAssertEqual(d[t.steps[0].id], day(11))
        XCTAssertEqual(d[t.steps[1].id], day(21))
        XCTAssertEqual(d[t.steps[2].id], day(31))
        t.deadline = nil
        XCTAssertTrue(t.dueDates().isEmpty, "no deadline, no auto dates")
    }

    func testWeightedSplit() {
        let t = CollectionTimeline(start: day(1), deadline: day(31),
                                   steps: [.init("A", weight: 1), .init("B", weight: 2)])
        XCTAssertEqual(t.dueDates()[t.steps[0].id], day(11))
        XCTAssertEqual(t.dueDates()[t.steps[1].id], day(31))
    }

    func testManualStepInTheMiddle() {
        let t = CollectionTimeline(start: day(1), deadline: day(31), steps: [
            .init("A"), .init("B", manualDate: day(9)), .init("C"), .init("D")])
        let d = t.dueDates()
        XCTAssertEqual(d[t.steps[0].id], day(5), "A and B share Jan 1–9")
        XCTAssertEqual(d[t.steps[1].id], day(9))
        XCTAssertEqual(d[t.steps[2].id], day(20), "C and D share Jan 9–31")
        XCTAssertEqual(d[t.steps[3].id], day(31))
    }

    func testManualStepAtTheEndNeedsNoDeadline() {
        let t = CollectionTimeline(start: day(1), deadline: nil, steps: [
            .init("A"), .init("B", manualDate: day(21))])
        XCTAssertEqual(t.dueDates()[t.steps[0].id], day(11))
        XCTAssertEqual(t.dueDates()[t.steps[1].id], day(21))
    }

    func testStatusText() {
        var t = CollectionTimeline(start: day(1), deadline: day(31), steps: [.init("A"), .init("B")])
        XCTAssertEqual(t.status(of: t.steps[0], today: day(6)), "10 days left")
        XCTAssertEqual(t.status(of: t.steps[1], today: day(31)), "Today")
        XCTAssertEqual(t.status(of: t.steps[0], today: day(19)), "3 days late")
        XCTAssertEqual(t.status(of: t.steps[0], today: day(17)), "1 day late")
        XCTAssertEqual(t.status(of: t.steps[0], today: day(15)), "1 day left")
        t.steps[0].done = true
        XCTAssertEqual(t.status(of: t.steps[0], today: day(19)), "Done")
        t.deadline = nil
        XCTAssertEqual(t.status(of: t.steps[1], today: day(19)), "Set a deadline")
    }

    func testBothStandardSetsScheduleToTheDeadline() {
        for set in CollectionTimeline.StandardSet.allCases {
            let t = CollectionTimeline(start: day(1), deadline: day(31), steps: set.steps)
            let d = t.dueDates()
            XCTAssertEqual(d.count, 6, set.title)
            XCTAssertEqual(d[t.steps.last!.id], day(31), set.title)
            let ordered = t.steps.compactMap { d[$0.id] }
            XCTAssertEqual(ordered, ordered.sorted(), "\(set.title) dates run in order")
        }
        let runway = CollectionTimeline.standard(.runway)
        XCTAssertEqual(runway.steps.first?.title, "Research & concept")
        let brand = CollectionTimeline.standard(.production)
        XCTAssertEqual(brand.steps.map(\.weight), [4.5, 6, 9, 12, 3, 9])
    }

    func testSwitchingKeepsEachSetsSteps() {
        var t = CollectionTimeline.standard(.runway, start: day(1))
        t.deadline = day(31)
        t.steps[0].done = true
        t.steps[1].title = "Line-up"
        t.steps[2].manualDate = day(10)
        t.showing = .production
        XCTAssertEqual(t.steps.first?.title, "Concept & range plan")
        XCTAssertFalse(t.steps.contains { $0.done })
        t.steps[0].done = true
        t.showing = .runway
        XCTAssertTrue(t.steps[0].done)
        XCTAssertEqual(t.steps[1].title, "Line-up")
        XCTAssertEqual(t.steps[2].manualDate, day(10))
        XCTAssertEqual(t.deadline, day(31), "the deadline is shared")
        t.showing = .production
        XCTAssertTrue(t.steps[0].done, "the Brand tick is still there")
    }

    func testNewTimelineUsesTheLastChosenSet() {
        let saved = TimelineDefaults.store
        let suite = "TimelineTests-\(UUID())"
        TimelineDefaults.store = UserDefaults(suiteName: suite)!
        defer {
            UserDefaults().removePersistentDomain(forName: suite)
            TimelineDefaults.store = saved
        }
        XCTAssertEqual(CollectionTimeline.standard().showing, .runway, "Runway until a choice is made")
        TimelineDefaults.lastSet = .production
        let t = CollectionTimeline.standard()
        XCTAssertEqual(t.showing, .production)
        XCTAssertEqual(t.steps.first?.title, "Concept & range plan")
        let plan = PageTemplates.collection.makeBlocks().first { $0.kind == .timeline }?.timeline
        XCTAssertEqual(plan?.showing, .production, "a new Collection Plan follows the choice too")
    }

    func testOlderSingleListReadsAsRunway() throws {
        let old = """
        {"start": 0, "steps": [{"id": "\(UUID().uuidString)", "title": "Old step", "weight": 1, "done": true}]}
        """
        let t = try JSONDecoder().decode(CollectionTimeline.self, from: Data(old.utf8))
        XCTAssertEqual(t.showing, .runway)
        XCTAssertEqual(t.runwaySteps.map(\.title), ["Old step"])
        XCTAssertEqual(t.brandSteps.count, 6)
    }

    func testRoundTripAndPaste() {
        var t = CollectionTimeline.standard(.runway, start: day(1))
        t.deadline = day(31)
        t.showing = .production
        XCTAssertEqual(CollectionTimeline.decode(t.encoded()!), t)
        let block = Block(kind: .timeline, order: 0)
        block.timeline = t
        XCTAssertEqual(BlockClip(blocks: [block]).makeBlocks().first?.timeline, t)
    }

    func testCollectionPlanUsesRunwayTimeline() {
        let saved = TimelineDefaults.store
        let suite = "TimelineTests-\(UUID())"
        TimelineDefaults.store = UserDefaults(suiteName: suite)!
        defer {
            UserDefaults().removePersistentDomain(forName: suite)
            TimelineDefaults.store = saved
        }
        let blocks = PageTemplates.collection.makeBlocks()
        let timeline = blocks.first { $0.kind == .timeline }?.timeline
        XCTAssertEqual(timeline?.steps.first?.title, "Research & concept")
        XCTAssertFalse(blocks.contains { $0.kind == .table && $0.caption == "Timeline" })
    }
}
