import ComposableArchitecture
import Foundation
import NicholsKernel

/// Capability: who the pet is — name, species, personality — and the small
/// affection gain from being poked.
@Reducer
public struct Identity {
    public typealias State = PetState
    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            IdentityLogic.apply(&state, action: action)
            return .none
        }
    }
}
