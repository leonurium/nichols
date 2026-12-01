import ComposableArchitecture
import Foundation
import NicholsKernel
import NicholsNeeds
import NicholsFeeding
import NicholsRest
import NicholsIdentity
import NicholsPlay

/// The composed root reducer.
///
/// All capabilities mutate the same `PetState` and speak the same `AppAction`
/// (ADR-014), so a single action fans out to every capability that cares about
/// it — `feed` raises satiety via `Feeding` while `Needs` keeps the clock honest.
///
/// Each capability exposes its mutation as a **pure function** (`NeedsLogic`,
/// `FeedingLogic`, …) as well as a reducer. The root composes the functions,
/// which avoids invoking a reducer directly — a pattern TCA deprecated,
/// recommending instead that such logic "be invoked by either reducer."
@Reducer
public struct AppReducer {
    /// `ObservableState` must live on a type TCA's macro owns, so the pet is
    /// wrapped. `NicholsKernel` therefore stays free of any TCA dependency.
    @ObservableState
    public struct State: Equatable, Sendable {
        public var pet: PetState

        public init(pet: PetState) {
            self.pet = pet
        }
    }

    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            AppReducer.apply(&state.pet, action: action)
            return .none
        }
    }

    /// One pass over every capability, in a fixed order.
    ///
    /// Order matters for synchronous mutation only; the current capabilities
    /// touch disjoint fields apart from `happiness`, where addition commutes.
    @discardableResult
    public static func apply(_ pet: inout PetState, action: AppAction) -> Bool {
        var handled = false
        if NeedsLogic.apply(&pet, action: action) { handled = true }
        if FeedingLogic.apply(&pet, action: action) { handled = true }
        if RestLogic.apply(&pet, action: action) { handled = true }
        if IdentityLogic.apply(&pet, action: action) { handled = true }
        if PlayLogic.apply(&pet, action: action) { handled = true }
        return handled
    }
}
