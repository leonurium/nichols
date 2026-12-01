import Foundation
import NicholsKernel

/// Capability: play, cleanliness, and poop removal. Pure function, callable by
/// both the `Play` reducer and the root `AppReducer`.
public enum PlayLogic {
    @discardableResult
    public static func apply(_ pet: inout PetState, action: AppAction) -> Bool {
        switch action {
        case .play:
            guard !pet.isSleeping, pet.energy > Balance.playEnergyFloor else { return true }
            pet.happiness += Balance.playHappinessGain
            pet.energy -= Balance.playEnergyCost
            pet.satiety -= 2
            pet.clamp()
            return true

        case .clean:
            pet.poop.removeAll()
            pet.hygiene += Balance.cleanHygieneGain
            pet.happiness += Balance.cleanHappinessGain
            pet.clamp()
            return true

        case .removePoop(let id):
            pet.poop.removeAll { $0.id == id }
            pet.hygiene += 8
            pet.clamp()
            return true

        default:
            return false
        }
    }
}
