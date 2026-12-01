import Foundation

/// Maps a *resulting* state change to what the UI should show.
///
/// Historically this logic lived in `Simulator.apply`, mixed together with the
/// mutations themselves. Now the capability reducers own all mutation (see
/// `NicholsAppFeature`), and this type answers only one question: given the
/// action and the state it produced, what should the pet display?
///
/// It is pure and has no dependencies, which is why it lives in the kernel.
public enum Presenter {
    public static func reaction(
        for action: AppAction,
        from before: PetState,
        to after: PetState
    ) -> Reaction {
        switch action {
        case .feed:
            if after.isSleeping {
                return Reaction(pose: .sleeping, lineKey: .sleepingHard, settlePose: .sleeping)
            }
            return Reaction(
                pose: .eating,
                lineKey: .fed,
                transientDuration: 1.4,
                settlePose: Mood.derive(after).pose
            )

        case .play:
            if after.isSleeping {
                return Reaction(pose: .sleeping, lineKey: .sleepingHard, settlePose: .sleeping)
            }
            // A play that did not spend energy was refused.
            if after.energy >= before.energy {
                return Reaction(pose: .sad, lineKey: .tooTired, settlePose: Mood.derive(after).pose)
            }
            return Reaction(
                pose: .playing,
                lineKey: .played,
                transientDuration: 0.9,
                settlePose: Mood.derive(after).pose
            )

        case .clean:
            let hadPoop = !before.poop.isEmpty
            return Reaction(
                pose: .happy,
                mouthCurve: 0.6,
                lineKey: hadPoop ? .cleaned : .alreadyClean,
                transientDuration: 1.0,
                settlePose: Mood.derive(after).pose
            )

        case .removePoop:
            return Reaction(pose: .happy, lineKey: .cleaned, settlePose: Mood.derive(after).pose)

        case .sleep:
            return Reaction(pose: .sleeping, lineKey: .goodNight, settlePose: .sleeping)

        case .wake:
            return Reaction(pose: .sleepy, lineKey: .wokeUp, settlePose: Mood.derive(after).pose)

        case .talk:
            return Reaction(
                pose: .happy,
                mouthCurve: 0.4,
                allowsModel: true,
                settlePose: Mood.derive(after).pose
            )

        case .poke:
            if after.isSleeping {
                return Reaction(pose: .sleeping, lineKey: .sleepingHard, settlePose: .sleeping)
            }
            return Reaction(pose: .happy, mouthCurve: 0.3, lineKey: nil, settlePose: Mood.derive(after).pose)

        case .advance, .setSpecies, .setName, .setPersonality:
            return Reaction(pose: Mood.derive(after).pose, settlePose: Mood.derive(after).pose)
        }
    }
}

public extension Mood {
    /// Pure priority: critical wins, then the most urgent need, then loneliness, then contentment.
    static func derive(_ state: PetState) -> Mood {
        if state.isCritical { return .critical }
        if state.satiety <= 30 { return .hungry }
        if state.energy <= 25 { return .sleepy }
        if state.hygiene <= 30 { return .dirty }
        if state.happiness <= 35 { return .lonely }
        if state.happiness >= 70 { return .happy }
        return .content
    }

    var pose: Pose {
        switch self {
        case .happy: return .happy
        case .content: return .rest
        case .hungry: return .hungry
        case .sleepy: return .sleepy
        case .dirty: return .dirty
        case .lonely: return .sad
        case .critical: return .sad
        }
    }

    var lineKey: LineKey {
        switch self {
        case .happy: return .happy
        case .content: return .content
        case .hungry: return .hungry
        case .sleepy: return .sleepy
        case .dirty: return .dirty
        case .lonely: return .lonely
        case .critical: return .critical
        }
    }
}
