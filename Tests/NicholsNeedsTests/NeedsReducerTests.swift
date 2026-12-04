import ComposableArchitecture
import XCTest
@testable import NicholsKernel
@testable import NicholsNeeds

final class NeedsReducerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func pet() -> PetState {
        PetState.newborn(name: "Test", species: .cat, personality: .lazy, now: t0)
    }

    /// One hour awake: all four stats decay at their configured rates.
    @MainActor
    func testAdvanceOneHourDecaysAtConfiguredRates() async {
        let store = TestStore(initialState: pet()) {
            Needs()
        }

        await store.send(.advance(to: t0.addingTimeInterval(3600))) {
            $0.satiety = Balance.startSatiety - Balance.satietyPerHour
            $0.energy = Balance.startEnergy - Balance.energyPerHour
            $0.hygiene = Balance.startHygiene - Balance.hygienePerHour
            $0.happiness = Balance.startHappiness - Balance.happinessPerHour
            $0.derivedTick = self.t0.addingTimeInterval(3600)
        }
    }

    /// Advancing to the same instant twice must be a no-op the second time.
    @MainActor
    func testAdvanceIsIdempotentForSameInstant() async {
        let first = t0.addingTimeInterval(3600)
        var stateAfterFirstAdvance = pet()
        Decay.advance(&stateAfterFirstAdvance, to: first)

        let store = TestStore(initialState: stateAfterFirstAdvance) {
            Needs()
        }

        await store.send(.advance(to: first))
    }

    /// A backwards clock is ignored rather than adding stats back.
    @MainActor
    func testBackwardsClockIsIgnored() async {
        let store = TestStore(initialState: pet()) {
            Needs()
        }

        await store.send(.advance(to: t0.addingTimeInterval(-3600)))
    }

    /// Sleeping slows decay and restores energy.
    @MainActor
    func testSleepingSlowsDecayAndRestoresEnergy() async {
        var sleeping = pet()
        sleeping.isSleeping = true
        let energyBefore = sleeping.energy

        let store = TestStore(initialState: sleeping) {
            Needs()
        }

        await store.send(.advance(to: t0.addingTimeInterval(3600))) {
            $0.satiety = Balance.startSatiety - Balance.satietyPerHour * Balance.sleepDecayFactor
            $0.hygiene = Balance.startHygiene - Balance.hygienePerHour * Balance.sleepDecayFactor
            $0.happiness = Balance.startHappiness - Balance.happinessPerHour * Balance.sleepDecayFactor
            $0.energy = min(100, energyBefore + Balance.energyRecoveryPerHour)
            $0.derivedTick = self.t0.addingTimeInterval(3600)
        }
    }

    /// Offline catch-up is capped: a 30-day absence may only apply 72h of decay.
    @MainActor
    func testCatchUpIsCapped() async {
        let thirtyDaysLater = t0.addingTimeInterval(30 * 86_400)

        // The reference value: exactly the capped window of decay.
        var capped = pet()
        Decay.advance(&capped, to: t0.addingTimeInterval(Balance.maxCatchUp))

        let store = TestStore(initialState: pet()) {
            Needs()
        }

        await store.send(.advance(to: thirtyDaysLater)) {
            $0.satiety = capped.satiety
            $0.energy = capped.energy
            $0.hygiene = capped.hygiene
            $0.happiness = capped.happiness
            // The tick still moves to the instant asked for; only the amount of
            // decay applied is clamped.
            $0.derivedTick = thirtyDaysLater
        }
    }

    /// Poop accelerates hygiene loss.
    @MainActor
    func testPoopAcceleratesHygieneLoss() async {
        var dirty = pet()
        dirty.poop = [Poop(createdAt: t0), Poop(createdAt: t0)]

        let store = TestStore(initialState: dirty) {
            Needs()
        }

        await store.send(.advance(to: t0.addingTimeInterval(3600))) {
            $0.satiety = Balance.startSatiety - Balance.satietyPerHour
            $0.energy = Balance.startEnergy - Balance.energyPerHour
            $0.happiness = Balance.startHappiness - Balance.happinessPerHour
            $0.hygiene = Balance.startHygiene
                - Balance.hygienePerHour
                - 2 * Balance.hygienePerPoopPerHour
            $0.derivedTick = self.t0.addingTimeInterval(3600)
        }
    }

    /// Actions this capability does not own must not touch state.
    @MainActor
    func testIgnoresForeignActions() async {
        let store = TestStore(initialState: pet()) {
            Needs()
        }

        await store.send(.feed(at: self.t0))
    }
}
