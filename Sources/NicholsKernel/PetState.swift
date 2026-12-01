import Foundation

public struct Poop: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let createdAt: Date

    public init(id: UUID = UUID(), createdAt: Date) {
        self.id = id
        self.createdAt = createdAt
    }
}

public struct PetState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var name: String
    public var species: Species
    public var personality: Personality

    public var satiety: Double
    public var energy: Double
    public var hygiene: Double
    public var happiness: Double

    public var isSleeping: Bool
    /// Wall-clock instant these stats were last brought forward.
    public var derivedTick: Date
    public var createdAt: Date
    public var poop: [Poop]
    public var feedCountSincePoop: Int
    public var lastInteraction: Date

    public init(
        schemaVersion: Int = PetState.currentSchemaVersion,
        name: String,
        species: Species,
        personality: Personality,
        satiety: Double = Balance.startSatiety,
        energy: Double = Balance.startEnergy,
        hygiene: Double = Balance.startHygiene,
        happiness: Double = Balance.startHappiness,
        isSleeping: Bool = false,
        derivedTick: Date,
        createdAt: Date,
        poop: [Poop] = [],
        feedCountSincePoop: Int = 0,
        lastInteraction: Date
    ) {
        self.schemaVersion = schemaVersion
        self.name = name
        self.species = species
        self.personality = personality
        self.satiety = satiety
        self.energy = energy
        self.hygiene = hygiene
        self.happiness = happiness
        self.isSleeping = isSleeping
        self.derivedTick = derivedTick
        self.createdAt = createdAt
        self.poop = poop
        self.feedCountSincePoop = feedCountSincePoop
        self.lastInteraction = lastInteraction
    }

    public static func newborn(name: String, species: Species, personality: Personality, now: Date) -> PetState {
        PetState(
            name: name,
            species: species,
            personality: personality,
            derivedTick: now,
            createdAt: now,
            lastInteraction: now
        )
    }

    public mutating func clamp() {
        satiety = satiety.clamped(to: Balance.statRange)
        energy = energy.clamped(to: Balance.statRange)
        hygiene = hygiene.clamped(to: Balance.statRange)
        happiness = happiness.clamped(to: Balance.statRange)
    }

    public var lowestStat: Double {
        min(min(satiety, energy), min(hygiene, happiness))
    }

    public var isCritical: Bool {
        lowestStat <= Balance.criticalThreshold
    }

    public var daysTogether: Int {
        max(1, Int(derivedTick.timeIntervalSince(createdAt) / 86_400) + 1)
    }
}

extension Comparable {
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
