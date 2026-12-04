import ComposableArchitecture
import XCTest
@testable import NicholsKernel
@testable import NicholsNeeds
@testable import NicholsRest

final class RestReducerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func pet() -> PetState {
        PetState.newborn(name: "Test", species: .bear, personality: .hyper, now: t0)
    }

    @MainActor
    func testSleepAndWakeToggleTheFlag() async {
        let store = TestStore(initialState: pet()) {
            Rest()
        }

        await store.send(.sleep) { $0.isSleeping = true }
        await store.send(.wake) { $0.isSleeping = false }
    }

    @MainActor
    func testSleepingTwiceIsIdempotent() async {
        var sleeping = pet()
        sleeping.isSleeping = true

        let store = TestStore(initialState: sleeping) {
            Rest()
        }

        await store.send(.sleep)
    }

    @MainActor
    func testIgnoresForeignActions() async {
        let store = TestStore(initialState: pet()) {
            Rest()
        }

        await store.send(.play)
        await store.send(.advance(to: self.t0))
    }

    /// The composition proof: `Rest` flips the flag, and `Needs` then applies a
    /// different decay regime for the same elapsed time. This is the behaviour
    /// that made shared state necessary, and it is only observable when the two
    /// capabilities are combined.
    @MainActor
    func testCombinedSleepChangesDecayRegime() async {
        let oneHourLater = t0.addingTimeInterval(3600)
        let energyBefore = pet().energy

        let store = TestStore(initialState: pet()) {
            CombineReducers {
                Rest()
                Needs()
            }
        }

        await store.send(.sleep) { $0.isSleeping = true }

        await store.send(.advance(to: oneHourLater)) {
            // Sleep regime: slower decay, energy recovers.
            $0.satiety = Balance.startSatiety - Balance.satietyPerHour * Balance.sleepDecayFactor
            $0.hygiene = Balance.startHygiene - Balance.hygienePerHour * Balance.sleepDecayFactor
            $0.happiness = Balance.startHappiness - Balance.happinessPerHour * Balance.sleepDecayFactor
            $0.energy = min(100, energyBefore + Balance.energyRecoveryPerHour)
            $0.derivedTick = oneHourLater
        }
    }
}
