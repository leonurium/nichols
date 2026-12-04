import ComposableArchitecture
import Foundation
import NicholsKernel

/// Capability: the on-bar scene — where the pet is, food on the ground, walking,
/// and reaction hops.
///
/// This is the same shape as the other capabilities (ADR-014): a reducer over
/// shared state, plus a pure logic function the root reducer can call without
/// invoking a reducer directly (ADR-019). Extracted from `AppModel` so the AppKit
/// adapter stops owning domain logic.
@Reducer
public struct Scene {
    public typealias State = PetState
    public typealias Action = AppAction

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { _, _ in
            // The scene is presentational (PlaySession), not pet state, so this
            // reducer intentionally mutates nothing. It exists so the capability
            // can be composed and tested alongside the others.
            .none
        }
    }
}
