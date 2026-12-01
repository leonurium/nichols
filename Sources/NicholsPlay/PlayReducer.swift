import ComposableArchitecture
import Foundation
import NicholsKernel

/// Capability: play and cleanliness — the two interactions that mostly spend or
/// restore hygiene and happiness rather than satiety.
@Reducer
public struct Play {
    public typealias State = PetState
    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            PlayLogic.apply(&state, action: action)
            return .none
        }
    }
}
