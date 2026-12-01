import XCTest
@testable import NicholsKernel

/// `Presenter` maps a state change to a display. Mutation itself is tested in
/// each capability's own suite (`NicholsNeedsTests`, `NicholsFeedingTests`, …).
final class PresenterTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func pet() -> PetState {
        PetState.newborn(name: "T", species: .cat, personality: .lazy, now: t0)
    }

    func testFeedShowsEatingThenSettlesToMood() {
        let after = pet()
        let reaction = Presenter.reaction(for: .feed(at: t0), from: pet(), to: after)
        XCTAssertEqual(reaction.pose, .eating)
        XCTAssertEqual(reaction.lineKey, .fed)
        XCTAssertEqual(reaction.transientDuration, 1.4)
        XCTAssertEqual(reaction.settlePose, Mood.derive(after).pose)
    }

    func testFeedWhileSleepingShowsSleeping() {
        var after = pet()
        after.isSleeping = true
        let reaction = Presenter.reaction(for: .feed(at: t0), from: pet(), to: after)
        XCTAssertEqual(reaction.pose, .sleeping)
        XCTAssertEqual(reaction.lineKey, .sleepingHard)
    }

    /// Energy unchanged means the play was refused.
    func testRefusedPlayShowsSad() {
        let state = pet()
        let reaction = Presenter.reaction(for: .play, from: state, to: state)
        XCTAssertEqual(reaction.pose, .sad)
        XCTAssertEqual(reaction.lineKey, .tooTired)
    }

    func testAcceptedPlayShowsPlaying() {
        var after = pet()
        after.energy -= Balance.playEnergyCost
        let reaction = Presenter.reaction(for: .play, from: pet(), to: after)
        XCTAssertEqual(reaction.pose, .playing)
        XCTAssertEqual(reaction.lineKey, .played)
    }

    func testCleanReportsWhetherThereWasPoop() {
        var dirty = pet()
        dirty.poop = [Poop(createdAt: t0)]
        let clean = Presenter.reaction(for: .clean, from: dirty, to: pet())
        XCTAssertEqual(clean.lineKey, .cleaned)

        let alreadyClean = Presenter.reaction(for: .clean, from: pet(), to: pet())
        XCTAssertEqual(alreadyClean.lineKey, .alreadyClean)
    }

    func testTalkAllowsModel() {
        let reaction = Presenter.reaction(for: .talk, from: pet(), to: pet())
        XCTAssertTrue(reaction.allowsModel)
    }

    func testSleepAndWakeHaveOwnPoses() {
        var asleep = pet()
        asleep.isSleeping = true
        XCTAssertEqual(Presenter.reaction(for: .sleep, from: pet(), to: asleep).pose, .sleeping)
        XCTAssertEqual(Presenter.reaction(for: .wake, from: asleep, to: pet()).pose, .sleepy)
    }

    func testPokeWhileSleepingShowsSleeping() {
        var asleep = pet()
        asleep.isSleeping = true
        XCTAssertEqual(Presenter.reaction(for: .poke, from: asleep, to: asleep).pose, .sleeping)
    }

    func testPassiveActionsDoNotRaiseLines() {
        let reaction = Presenter.reaction(for: .advance(to: t0), from: pet(), to: pet())
        XCTAssertNil(reaction.lineKey)
        XCTAssertNil(reaction.transientDuration)
    }
}
