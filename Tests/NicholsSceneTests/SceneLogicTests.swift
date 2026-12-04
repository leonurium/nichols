import XCTest
@testable import NicholsKernel
@testable import NicholsScene

/// Tap resolution used to live in the AppKit adapter, where it could not be
/// tested. These were the rules behind three separate "tapping does nothing" bugs.
final class SceneLogicTests: XCTestCase {
    private func scene(petX: Double = 0.5) -> PlaySession {
        var s = PlaySession.resting
        s.petX = petX
        return s
    }

    func testTapOnPoopCleansIt() {
        for x in PlaySession.poopPositions(count: 3) {
            XCTAssertEqual(
                SceneLogic.resolveTap(at: x, scene: scene(), poopCount: 3, isSleeping: false),
                .cleanPoop,
                "poop at \(x) must be hittable"
            )
        }
    }

    func testTapOnPetPetsIt() {
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 0.5, scene: scene(petX: 0.5), poopCount: 0, isSleeping: false),
            .pet
        )
    }

    func testTapOnSleepingPetWakesIt() {
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 0.5, scene: scene(petX: 0.5), poopCount: 0, isSleeping: true),
            .wake
        )
    }

    func testTapOnEmptySpaceDropsFoodThere() {
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 0.15, scene: scene(petX: 0.8), poopCount: 0, isSleeping: false),
            .dropFood(at: 0.15)
        )
    }

    /// Poop takes priority: it is small, and missing it was the reported bug.
    func testPoopWinsOverPetWhenBothAreNear() {
        var s = scene(petX: 0.72)
        s.petX = 0.72
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 0.72, scene: s, poopCount: 1, isSleeping: false),
            .cleanPoop
        )
    }

    func testTapsOutsideTheBarAreClamped() {
        XCTAssertEqual(
            SceneLogic.resolveTap(at: -2, scene: scene(petX: 0.5), poopCount: 0, isSleeping: false),
            .dropFood(at: 0)
        )
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 9, scene: scene(petX: 0.5), poopCount: 0, isSleeping: false),
            .dropFood(at: 1)
        )
    }

    func testNoPoopMeansNoCleanIntent() {
        XCTAssertNotEqual(
            SceneLogic.resolveTap(at: 0.72, scene: scene(petX: 0.1), poopCount: 0, isSleeping: false),
            .cleanPoop
        )
    }
}

/// A sleeping pet ignores food (it was walking and eating in its sleep), and a tap
/// on it wakes it rather than petting.
final class SleepGuardTests: XCTestCase {
    func testSleepingPetIgnoresFoodDrops() {
        var s = PlaySession.resting
        s.petX = 0.2
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 0.9, scene: s, poopCount: 0, isSleeping: true),
            .ignore
        )
    }

    func testSleepingPetStillWakesWhenTapped() {
        var s = PlaySession.resting
        s.petX = 0.5
        XCTAssertEqual(
            SceneLogic.resolveTap(at: 0.5, scene: s, poopCount: 0, isSleeping: true),
            .wake
        )
    }

    func testSleepingPetCanStillBeCleanedAround() {
        let spots = PlaySession.poopPositions(count: 2)
        XCTAssertEqual(
            SceneLogic.resolveTap(at: spots[0], scene: .resting, poopCount: 2, isSleeping: true),
            .cleanPoop,
            "cleaning should work while the pet sleeps"
        )
    }
}
