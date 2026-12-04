import XCTest
@testable import ToileCore

final class SewingTests: XCTestCase {

    func testEveryBuiltInOrderHasSteps() {
        for order in BuiltInSewingOrder.all {
            XCTAssertGreaterThan(order.steps.count, 5, order.garment)
            XCTAssertEqual(order.steps.last?.title, "Final press", order.garment)
        }
    }

    func testStartingGivesFreshUntickedSteps() {
        let garment = BuiltInSewingOrder.pants.start()
        XCTAssertEqual(garment.steps.count, BuiltInSewingOrder.pants.steps.count)
        XCTAssertTrue(garment.steps.allSatisfy { !$0.done })
        XCTAssertEqual(garment.progressText, "0 of \(garment.steps.count) done")
        XCTAssertEqual(garment.nextStep?.title, "Cut and mark all pieces")
    }

    func testFinishedFollowsTheTicks() {
        let garment = SewingOrder(name: "Test", garment: "Skirt", symbol: "triangle",
                                  steps: [SewingStep("A"), SewingStep("B")])
        var steps = garment.steps
        steps[0].done = true
        garment.steps = steps
        XCTAssertNil(garment.finishedAt)
        XCTAssertEqual(garment.nextStep?.title, "B")
        steps[1].done = true
        garment.steps = steps
        XCTAssertNotNil(garment.finishedAt)
        XCTAssertEqual(garment.progressText, "Done")
        steps[1].done = false
        garment.steps = steps
        XCTAssertNil(garment.finishedAt, "unticking a step reopens the garment")
    }

    func testSavedOrderIsATemplateWithoutTicks() {
        let garment = BuiltInSewingOrder.shirt.start()
        var steps = garment.steps
        steps[0].done = true
        garment.steps = steps
        let mine = garment.savedAsOrder(named: "My shirt")
        XCTAssertTrue(mine.isTemplate)
        XCTAssertTrue(mine.steps.allSatisfy { !$0.done })
        XCTAssertEqual(mine.steps.map(\.title), garment.steps.map(\.title))
    }

    func testPastedSewingBlockShowsTheSameGarment() {
        let block = Block(kind: .sewing, order: 0)
        let id = UUID()
        block.sewingID = id
        let pasted = BlockClip(blocks: [block]).makeBlocks()
        XCTAssertEqual(pasted.first?.sewingID, id)
    }
}
