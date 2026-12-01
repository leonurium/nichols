import Foundation
import NicholsKernel

/// Capability: four-stat decay, expressed as a pure function.
///
/// The logic lives here rather than inside the reducer's `Reduce` closure so it
/// can be invoked by two callers without either invoking the other's reducer:
/// the `Needs` reducer (for its own `TestStore` tests) and the root `AppReducer`
/// (which mutates the whole pet in one pass).
///
/// TCA's deprecation guidance is explicit: "don't invoke a reducer directly …
/// extract helpers that can be invoked by either reducer."
public enum NeedsLogic {
    @discardableResult
    public static func apply(_ pet: inout PetState, action: AppAction) -> Bool {
        guard case .advance(let now) = action else { return false }
        Decay.advance(&pet, to: now)
        return true
    }
}
