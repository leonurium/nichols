import Foundation
import NicholsKernel

/// Capability: sleeping and waking. Sleep itself only flips a flag; the energy
/// consequence is applied continuously by `NeedsLogic`, so this stays tiny.
public enum RestLogic {
    @discardableResult
    public static func apply(_ pet: inout PetState, action: AppAction) -> Bool {
        switch action {
        case .sleep:
            pet.isSleeping = true
            return true
        case .wake:
            pet.isSleeping = false
            return true
        default:
            return false
        }
    }
}
