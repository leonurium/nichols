import ComposableArchitecture
import XCTest
@testable import NicholsAppFeature
@testable import NicholsKernel

/// End-to-end proof that the composed reducer behaves as one system: a single
/// action reaches every capability that cares about it.
final class AppReducerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func state() -> AppReducer.State {
        AppReducer.State(pet: PetState.newborn(
            name: "Mochi", species: .cat, personality: .lazy, now: t0
        ))
    }

    @MainActor
    func testFeedReachesFeedingWhileNeedsHandlesTheClock() async {
        var initial = state()
        initial.pet.satiety = 40

        let store = TestStore(initialState: initial) {
            AppReducer()
        }

        await store.send(.feed(at: t0)) {
            $0.pet.satiety = 40 + Balance.feedSatietyGain
            $0.pet.happiness = Balance.startHappiness + 4
            $0.pet.feedCountSincePoop = 1
        }
    }

    /// Sleep is applied by `Rest` and its effect on decay by `Needs` — proving
    /// the two capabilities genuinely share state.
    @MainActor
    func testSleepThenAdvanceUsesSleepRegime() async {
        let oneHour = t0.addingTimeInterval(3600)
        let energyBefore = state().pet.energy

        let store = TestStore(initialState: state()) {
            AppReducer()
        }

        await store.send(.sleep) { $0.pet.isSleeping = true }

        await store.send(.advance(to: oneHour)) {
            $0.pet.satiety = Balance.startSatiety - Balance.satietyPerHour * Balance.sleepDecayFactor
            $0.pet.hygiene = Balance.startHygiene - Balance.hygienePerHour * Balance.sleepDecayFactor
            $0.pet.happiness = Balance.startHappiness - Balance.happinessPerHour * Balance.sleepDecayFactor
            $0.pet.energy = min(100, energyBefore + Balance.energyRecoveryPerHour)
            $0.pet.derivedTick = oneHour
        }
    }

    /// Identity edits and interaction effects coexist in one pass.
    @MainActor
    func testIdentityAndPlayCompose() async {
        let store = TestStore(initialState: state()) {
            AppReducer()
        }

        await store.send(.setName("Biscuit")) { $0.pet.name = "Biscuit" }
        await store.send(.setSpecies(.capybara)) { $0.pet.species = .capybara }

        let happinessBefore = store.state.pet.happiness
        await store.send(.play) {
            $0.pet.happiness = happinessBefore + Balance.playHappinessGain
            $0.pet.energy = Balance.startEnergy - Balance.playEnergyCost
            $0.pet.satiety = Balance.startSatiety - 2
        }
    }

    /// Cleaning clears poop and restores hygiene through `Play`.
    @MainActor
    func testCleanComposesWithHygiene() async {
        var initial = state()
        initial.pet.poop = [Poop(createdAt: t0)]
        initial.pet.hygiene = 40

        let store = TestStore(initialState: initial) {
            AppReducer()
        }

        await store.send(.clean) {
            $0.pet.poop = []
            $0.pet.hygiene = 40 + Balance.cleanHygieneGain
            $0.pet.happiness = Balance.startHappiness + Balance.cleanHappinessGain
        }
    }

    /// Every capability is reached by at least one action in a single pass.
    @MainActor
    func testAllCapabilitiesAreComposed() async {
        var initial = state()
        initial.pet.poop = [Poop(createdAt: t0)]
        initial.pet.hygiene = 50
        initial.pet.satiety = 40

        let store = TestStore(initialState: initial) {
            AppReducer()
        }

        // Identity
        await store.send(.setPersonality(.grumpy)) { $0.pet.personality = .grumpy }
        // Rest
        await store.send(.sleep) { $0.pet.isSleeping = true }
        await store.send(.wake) { $0.pet.isSleeping = false }
        // Play
        await store.send(.clean) {
            $0.pet.poop = []
            $0.pet.hygiene = 50 + Balance.cleanHygieneGain
            $0.pet.happiness = Balance.startHappiness + Balance.cleanHappinessGain
        }
        // Feeding
        await store.send(.feed(at: t0)) {
            $0.pet.satiety = 40 + Balance.feedSatietyGain
            $0.pet.happiness = Balance.startHappiness + Balance.cleanHappinessGain + 4
            $0.pet.feedCountSincePoop = 1
        }
        // Needs
        await store.send(.advance(to: t0.addingTimeInterval(3600))) {
            $0.pet.satiety -= Balance.satietyPerHour
            $0.pet.energy -= Balance.energyPerHour
            $0.pet.hygiene -= Balance.hygienePerHour
            $0.pet.happiness -= Balance.happinessPerHour
            $0.pet.derivedTick = self.t0.addingTimeInterval(3600)
        }
    }
}
