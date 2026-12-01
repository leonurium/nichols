import ComposableArchitecture
import Foundation
import NicholsKernel

/// Capability: keeping the pet's four stats current with elapsed time.
///
/// Shared-state capability reducer (ADR-014). The mutation itself lives in
/// `NeedsLogic` so the root `AppReducer` can invoke it without calling a reducer
/// directly (which TCA deprecates).
@Reducer
public struct Needs {
    public typealias State = PetState
    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            NeedsLogic.apply(&state, action: action)
            return .none
        }
    }
}
