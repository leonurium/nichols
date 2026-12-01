import Foundation
import NicholsKernel

/// Capability: feeding and the consequences of feeding. Pure function, callable
/// by both the `Feeding` reducer and the root `AppReducer`.
public enum FeedingLogic {
    @discardableResult
    public static func apply(_ pet: inout PetState, action: AppAction) -> Bool {
        guard case .feed(let now) = action else { return false }
        guard !pet.isSleeping else { return true }

        pet.satiety += Balance.feedSatietyGain
        pet.happiness += 4
        pet.feedCountSincePoop += 1
        pet.clamp()
        PoopScheduler.maybeSpawn(&pet, at: now)
        return true
    }
}
