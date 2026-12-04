import XCTest
@testable import NicholsKernel

/// The on-bar scene: dropping food, walking to it, eating. Driven by discrete
/// buttons because the Touch Bar reports no tap coordinates (ADR-033).
final class PlaySessionTests: XCTestCase {
    func testDroppingFoodStartsWalking() {
        var s = PlaySession.resting
        s.dropFood(at: 0.8)
        XCTAssertEqual(s.food.count, 1)
        XCTAssertEqual(s.activity, .walkingToFood)
        XCTAssertEqual(s.targetX, 0.8)
    }

    func testFoodIsClampedIntoReachableRange() {
        var s = PlaySession.resting
        s.dropFood(at: 5.0)
        XCTAssertEqual(s.food.first?.x, 0.92)
        s.dropFood(at: -3.0)
        XCTAssertEqual(s.food.last?.x, 0.08)
    }

    func testPetWalksTowardFoodAndArrives() {
        var s = PlaySession.resting
        s.dropFood(at: 0.9)

        var steps = 0
        while s.targetX != nil, steps < 100 {
            _ = s.step()
            steps += 1
        }
        XCTAssertLessThan(steps, 100, "the pet must reach the food, not loop forever")
        XCTAssertEqual(s.petX, 0.9, accuracy: 0.001)
        XCTAssertNotNil(s.reachableFood)
    }

    func testEatingRemovesTheFood() {
        var s = PlaySession.resting
        s.dropFood(at: 0.5)
        _ = s.step()
        let item = try! XCTUnwrap(s.reachableFood)
        s.eat(item)
        XCTAssertTrue(s.food.isEmpty)
        XCTAssertEqual(s.activity, .eating)
        XCTAssertNil(s.targetX)
    }

    func testMultipleFoodsAreEatenInOrder() {
        var s = PlaySession.resting
        s.dropFood(at: 0.3)
        s.dropFood(at: 0.7)
        XCTAssertEqual(s.food.count, 2)

        // Walk to the first, eat, settle, then the next becomes the target.
        while s.targetX != nil { _ = s.step() }
        if let first = s.reachableFood {
            s.eat(first)
            s.settle()
        }
        // The 0.7 item was the target (dropped last), so the 0.3 one remains and
        // becomes the next target.
        XCTAssertEqual(s.food.count, 1)
        XCTAssertEqual(s.targetX, 0.3)
    }

    func testSettleWithNoFoodGoesIdle() {
        var s = PlaySession.resting
        s.settle()
        XCTAssertEqual(s.activity, .idle)
        XCTAssertNil(s.targetX)
    }

    func testStepWithoutTargetDoesNothing() {
        var s = PlaySession.resting
        let before = s.petX
        XCTAssertFalse(s.step())
        XCTAssertEqual(s.petX, before)
    }
}
