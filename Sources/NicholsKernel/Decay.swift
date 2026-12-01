import Foundation

public enum Decay {
    /// Brings stats forward to `now`. Idempotent for a fixed `now`.
    /// Elapsed time is clamped so a long absence cannot erase a pet.
    public static func advance(_ state: inout PetState, to now: Date) {
        let rawElapsed = now.timeIntervalSince(state.derivedTick)
        guard rawElapsed > 0 else { return }

        let elapsed = min(rawElapsed, Balance.maxCatchUp)
        let hours = elapsed / 3600

        let sleepFactor = state.isSleeping ? Balance.sleepDecayFactor : 1.0

        state.satiety -= Balance.satietyPerHour * hours * sleepFactor
        state.hygiene -= (Balance.hygienePerHour
            + Double(state.poop.count) * Balance.hygienePerPoopPerHour) * hours * sleepFactor
        state.happiness -= Balance.happinessPerHour * hours * sleepFactor

        if state.isSleeping {
            state.energy += Balance.energyRecoveryPerHour * hours
        } else {
            state.energy -= Balance.energyPerHour * hours
        }

        state.derivedTick = now
        state.clamp()
    }

    /// Energy recovery is handled inside `advance`; waking keeps current energy.
    public static func wake(_ state: inout PetState) {
        state.isSleeping = false
    }
}
