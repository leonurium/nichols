import Foundation

/// Every tunable number in the simulation. Nothing else hardcodes a rate.
public enum Balance {
    public static let statRange: ClosedRange<Double> = 0...100

    // Starting values for a new pet.
    public static let startSatiety: Double = 80
    public static let startEnergy: Double = 80
    public static let startHygiene: Double = 85
    public static let startHappiness: Double = 75

    // Per-hour decay while awake.
    public static let satietyPerHour: Double = 4.0
    public static let energyPerHour: Double = 3.0
    public static let hygienePerHour: Double = 2.0
    public static let happinessPerHour: Double = 2.5

    /// Extra hygiene loss per uncleaned poop, per hour.
    public static let hygienePerPoopPerHour: Double = 6.0

    // Sleep modifiers.
    public static let sleepDecayFactor: Double = 0.35
    public static let energyRecoveryPerHour: Double = 18.0

    // Action effects.
    public static let feedSatietyGain: Double = 25
    public static let playHappinessGain: Double = 12
    public static let playEnergyCost: Double = 8
    public static let cleanHygieneGain: Double = 35
    public static let cleanHappinessGain: Double = 3
    public static let talkHappinessGain: Double = 10
    public static let pokeHappinessGain: Double = 1

    /// Energy below which Play is refused.
    public static let playEnergyFloor: Double = 15
    /// Any stat at or below this triggers the critical state.
    public static let criticalThreshold: Double = 15

    // Poop.
    public static let maxPoop: Int = 3
    /// Feeds required before a poop spawns.
    public static let feedsPerPoop: Int = 2
    /// Chance multiplier applied to the scheduled poop spawn.
    public static let poopSpawnJitter: Double = 0.25

    /// Offline catch-up is clamped to this many seconds (72 hours).
    public static let maxCatchUp: TimeInterval = 72 * 3600

    /// State is re-persisted at this interval while running.
    public static let heartbeatInterval: TimeInterval = 60

    /// Minimum duration for a long-press on the pet.
    public static let longPressDuration: TimeInterval = 0.5
}
