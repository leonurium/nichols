import ComposableArchitecture
import XCTest
@testable import NicholsKernel
@testable import NicholsPlay

final class PlayReducerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func pet() -> PetState {
        PetState.newborn(name: "Test", species: .bear, personality: .hyper, now: t0)
    }

    @MainActor
    func testPlaySpendsEnergyAndRaisesHappiness() async {
        var ready = pet()
        ready.energy = 80
        ready.happiness = 40

        let store = TestStore(initialState: ready) {
            Play()
        }

        await store.send(.play) {
            $0.energy = 80 - Balance.playEnergyCost
            $0.happiness = 40 + Balance.playHappinessGain
            $0.satiety = Balance.startSatiety - 2
        }
    }

    @MainActor
    func testPlayIsRefusedWhenExhausted() async {
        var tired = pet()
        tired.energy = Balance.playEnergyFloor - 1

        let store = TestStore(initialState: tired) {
            Play()
        }

        await store.send(.play)
    }

    @MainActor
    func testPlayIsRefusedWhileSleeping() async {
        var sleeping = pet()
        sleeping.isSleeping = true

        let store = TestStore(initialState: sleeping) {
            Play()
        }

        await store.send(.play)
    }

    @MainActor
    func testCleanRemovesPoopAndRestoresHygiene() async {
        var dirty = pet()
        dirty.poop = [Poop(createdAt: t0), Poop(createdAt: t0)]
        dirty.hygiene = 40
        dirty.happiness = 50

        let store = TestStore(initialState: dirty) {
            Play()
        }

        await store.send(.clean) {
            $0.poop = []
            $0.hygiene = 40 + Balance.cleanHygieneGain
            $0.happiness = 50 + Balance.cleanHappinessGain
        }
    }

    @MainActor
    func testRemoveSinglePoop() async {
        let first = Poop(createdAt: t0)
        let second = Poop(createdAt: t0)
        var dirty = pet()
        dirty.poop = [first, second]
        dirty.hygiene = 50

        let store = TestStore(initialState: dirty) {
            Play()
        }

        await store.send(.removePoop(first.id)) {
            $0.poop = [second]
            $0.hygiene = 58
        }
    }

    @MainActor
    func testHygieneIsClampedAtOneHundred() async {
        var clean = pet()
        clean.hygiene = 95

        let store = TestStore(initialState: clean) {
            Play()
        }

        await store.send(.clean) {
            $0.hygiene = 100
            $0.happiness = Balance.startHappiness + Balance.cleanHappinessGain
        }
    }
}
