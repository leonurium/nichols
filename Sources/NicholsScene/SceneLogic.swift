import Foundation
import NicholsKernel

/// Pure transitions for the on-bar scene.
///
/// Separated from the reducer so it is testable without a store and callable from
/// the root reducer. `PlaySession` holds the scene itself; these helpers express
/// what a tap means given the current state.
public enum SceneLogic {
    /// What a tap at `x` should do. Returned as a value so the caller decides how
    /// to apply it (mutate the session, fire a stat change, or nothing).
    public enum TapIntent: Equatable, Sendable {
        case cleanPoop
        case pet
        case wake
        case dropFood(at: Double)
        case ignore
    }

    /// Resolves a tap against the scene without mutating anything.
    ///
    /// Hit-testing lives here rather than in the view so the rules are testable:
    /// poop first (it is small and easy to miss), then the pet, then open space.
    public static func resolveTap(
        at x: Double,
        scene: PlaySession,
        poopCount: Int,
        isSleeping: Bool
    ) -> TapIntent {
        let clamped = min(max(x, 0), 1)

        if poopCount > 0 {
            let spots = PlaySession.poopPositions(count: poopCount)
            if let nearest = spots.min(by: { abs($0 - clamped) < abs($1 - clamped) }),
               abs(nearest - clamped) < 0.022 {
                return .cleanPoop
            }
        }

        if abs(clamped - scene.petX) < 0.12 {
            return isSleeping ? .wake : .pet
        }

        // A sleeping pet ignores food: dropping it would make the pet walk and eat
        // in its sleep, which was the reported behaviour.
        if isSleeping {
            return .ignore
        }

        return .dropFood(at: clamped)
    }

    /// Advances the scene by one step toward its target.
    public static func step(_ session: inout PlaySession, delta: Double = 0.05) -> Bool {
        session.step(delta: delta)
    }
}
