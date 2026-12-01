import ComposableArchitecture
import Foundation
import NicholsKernel

/// Capability: feeding the pet and scheduling the consequences of feeding.
///
/// Shared-state capability reducer (ADR-014): reduces over the whole `PetState`,
/// because feeding mutates satiety, happiness, the feed counter, and — via the
/// poop scheduler — hygiene, in one action.
@Reducer
public struct Feeding {
    public typealias State = PetState
    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            FeedingLogic.apply(&state, action: action)
            return .none
        }
    }
}
