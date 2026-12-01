import ComposableArchitecture
import XCTest
@testable import NicholsKernel
@testable import NicholsIdentity

final class IdentityReducerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func pet() -> PetState {
        PetState.newborn(name: "Mochi", species: .cat, personality: .lazy, now: t0)
    }

    @MainActor
    func testRenamingChangesOnlyTheName() async {
        let store = TestStore(initialState: pet()) {
            Identity()
        }

        await store.send(.setName("Biscuit")) { $0.name = "Biscuit" }
    }

    @MainActor
    func testRenameIsTrimmedAndCappedAtTwenty() async {
        let store = TestStore(initialState: pet()) {
            Identity()
        }

        await store.send(.setName("   a name that is far too long for a bar   ")) {
            $0.name = "a name that is far t"
        }
    }

    @MainActor
    func testSpeciesAndPersonalityChange() async {
        let store = TestStore(initialState: pet()) {
            Identity()
        }

        await store.send(.setSpecies(.capybara)) { $0.species = .capybara }
        await store.send(.setPersonality(.custom("dramatic"))) {
            $0.personality = .custom("dramatic")
        }
    }

    @MainActor
    func testPokeRaisesHappiness() async {
        var sad = pet()
        sad.happiness = 40

        let store = TestStore(initialState: sad) {
            Identity()
        }

        await store.send(.poke) { $0.happiness = 40 + Balance.pokeHappinessGain }
    }

    @MainActor
    func testIgnoresForeignActions() async {
        let store = TestStore(initialState: pet()) {
            Identity()
        }

        await store.send(.sleep)
        await store.send(.advance(to: self.t0))
    }
}
