import ComposableArchitecture
import XCTest
@testable import NicholsKernel
@testable import NicholsFeeding

final class FeedingReducerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func pet() -> PetState {
        PetState.newborn(name: "Test", species: .capybara, personality: .grumpy, now: t0)
    }

    /// Feeding raises satiety and happiness and advances the feed counter.
    @MainActor
    func testFeedRaisesSatietyAndCounts() async {
        var hungry = pet()
        hungry.satiety = 40
        hungry.happiness = 50

        let store = TestStore(initialState: hungry) {
            Feeding()
        }

        await store.send(.feed(at: t0)) {
            $0.satiety = 40 + Balance.feedSatietyGain
            $0.happiness = 54
            $0.feedCountSincePoop = 1
        }
    }

    /// The second feed must spawn exactly one poop — the cross-capability effect
    /// that motivated shared state in the first place.
    ///
    /// Exhaustivity is off here because `Poop` carries a random `UUID` that
    /// cannot be predicted in a state assertion; the resulting fields are
    /// asserted explicitly instead.
    @MainActor
    func testSecondFeedSpawnsPoop() async {
        var fedOnce = pet()
        fedOnce.feedCountSincePoop = Balance.feedsPerPoop - 1
        fedOnce.satiety = 50

        let store = TestStore(initialState: fedOnce) {
            Feeding()
        }
        store.exhaustivity = .off

        await store.send(.feed(at: t0))

        XCTAssertEqual(store.state.poop.count, 1)
        XCTAssertEqual(store.state.poop.first?.createdAt, t0)
        XCTAssertEqual(store.state.satiety, 50 + Balance.feedSatietyGain - 8)
        XCTAssertEqual(store.state.hygiene, Balance.startHygiene - 5)
        XCTAssertEqual(store.state.feedCountSincePoop, 0)
    }

    /// Feeding a sleeping pet does nothing at all.
    @MainActor
    func testFeedWhileSleepingIsIgnored() async {
        var sleeping = pet()
        sleeping.isSleeping = true
        sleeping.satiety = 30

        let store = TestStore(initialState: sleeping) {
            Feeding()
        }

        await store.send(.feed(at: t0))
    }

    /// Poop count is capped, so repeated feeding cannot overflow the bar.
    /// The feed counter still advances — only the spawn is blocked — which means
    /// an overdue pet poops on the next feed after one is cleaned.
    @MainActor
    func testPoopCountIsCapped() async {
        var full = pet()
        full.poop = (0..<Balance.maxPoop).map { _ in Poop(createdAt: t0) }
        full.feedCountSincePoop = Balance.feedsPerPoop
        full.satiety = 50
        let poopBefore = full.poop

        let store = TestStore(initialState: full) {
            Feeding()
        }

        await store.send(.feed(at: t0)) {
            $0.satiety = 50 + Balance.feedSatietyGain
            $0.happiness = Balance.startHappiness + 4
            $0.feedCountSincePoop = Balance.feedsPerPoop + 1
            $0.poop = poopBefore
        }
    }
}
