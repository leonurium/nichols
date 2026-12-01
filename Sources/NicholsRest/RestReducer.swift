import ComposableArchitecture
import Foundation
import NicholsKernel

/// Capability: sleeping and waking, and what sleep does to energy.
///
/// Shared-state capability reducer (ADR-014). The mutation lives in `RestLogic`
/// so the root `AppReducer` can invoke it without calling a reducer directly.
@Reducer
public struct Rest {
    public typealias State = PetState
    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            RestLogic.apply(&state, action: action)
            return .none
        }
    }
}
