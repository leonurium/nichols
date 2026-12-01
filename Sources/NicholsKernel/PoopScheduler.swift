import Foundation

public enum PoopScheduler {
    /// Spawns a poop when the feed counter hits the threshold, or when a well-fed
    /// pet is getting dirty. Jitter keeps it from feeling metronomic.
    public static func maybeSpawn(_ state: inout PetState, at now: Date) {
        guard state.poop.count < Balance.maxPoop else { return }

        let fedEnough = state.feedCountSincePoop >= Balance.feedsPerPoop
        let overlyFull = state.satiety > 90 && state.hygiene < 70
        guard fedEnough || overlyFull else { return }

        state.poop.append(Poop(createdAt: now))
        state.feedCountSincePoop = 0
        state.satiety -= 8
        state.hygiene -= 5
        state.clamp()
    }
}
