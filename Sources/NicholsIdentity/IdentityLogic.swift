import Foundation
import NicholsKernel

/// Capability: who the pet is, plus the small affection gain from being poked.
public enum IdentityLogic {
    @discardableResult
    public static func apply(_ pet: inout PetState, action: AppAction) -> Bool {
        switch action {
        case .setSpecies(let species):
            pet.species = species
            return true

        case .setName(let name):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            pet.name = String(trimmed.prefix(20))
            return true

        case .setPersonality(let personality):
            pet.personality = personality
            return true

        case .poke:
            pet.happiness += Balance.pokeHappinessGain
            pet.clamp()
            return true

        default:
            return false
        }
    }
}
