import Foundation

/// Transient on-bar state for the interactive scene: food that has been dropped,
/// where the pet is heading, and what it is doing.
///
/// The Touch Bar gives no tap coordinates (ADR-033), so this is driven by discrete
/// buttons rather than by where a tap landed. It is purely presentational: the
/// simulation still owns the stats.
public struct PlaySession: Equatable, Sendable {
    public enum Activity: Equatable, Sendable {
        case idle
        case walkingToFood
        case eating
        case happy
    }

    /// Food items currently on the bar, in bar-x order.
    public var food: [Food]
    /// The pet's position, normalised 0...1 across the pet's play area.
    public var petX: Double
    /// Where the pet is walking to, if anywhere.
    public var targetX: Double?
    public var activity: Activity
    /// Cells of hop for a reaction burst, decaying to 0. Set on a tap or pet so
    /// the pet visibly jumps instead of just changing pose.
    public var reactionHop: Double = 0

    public struct Food: Equatable, Sendable, Identifiable {
        public let id: UUID
        public let x: Double

        public init(id: UUID = UUID(), x: Double) {
            self.id = id
            self.x = x
        }
    }

    public static let resting = PlaySession(
        food: [], petX: 0.5, targetX: nil, activity: .idle, reactionHop: 0
    )

    /// Starts a jump: three cells up, decaying in `decay`.
    public mutating func startReaction() {
        reactionHop = 3
        activity = .happy
    }

    public mutating func decayReaction(_ amount: Double = 0.5) {
        reactionHop = max(0, reactionHop - amount)
    }

    /// Drops food at a position. Clamped so it is always reachable.
    public mutating func dropFood(at x: Double) {
        let clamped = min(max(x, 0.08), 0.92)
        food.append(Food(x: clamped))
        targetX = clamped
        activity = .walkingToFood
    }

    /// Moves the pet one step toward its target. Returns true when it arrived.
    public mutating func step(delta: Double = 0.06) -> Bool {
        guard let target = targetX else { return false }
        if abs(petX - target) <= delta {
            petX = target
            targetX = nil
            return true
        }
        petX += target > petX ? delta : -delta
        return false
    }

    /// The food the pet has reached, if any.
    public var reachableFood: Food? {
        food.first { abs($0.x - petX) <= 0.07 }
    }

    public mutating func eat(_ item: Food) {
        food.removeAll { $0.id == item.id }
        activity = .eating
        targetX = nil
    }

    /// Normalised x positions of the poop glyphs, matching the renderer.
    /// The scene draws up to three at the right end; the hit test must use the
    /// same positions or taps land where nothing is drawn.
    public static func poopPositions(count: Int) -> [Double] {
        let slots = min(max(count, 0), 3)
        // Kept away from the right edge: the treeline is drawn there, and brown
        // glyphs on brown trees were invisible. These sit on open grass, spread
        // leftward from 0.72.
        let anchors: [Double] = [0.72, 0.64, 0.56]
        return Array(anchors.prefix(slots))
    }

    public mutating func settle() {
        guard !food.isEmpty else {
            activity = .idle
            targetX = nil
            return
        }
        activity = .walkingToFood
        // Head for the NEAREST food. Using `food.first` sent the pet back to a
        // distant item it had already walked past.
        let nearest = food.min { abs($0.x - petX) < abs($1.x - petX) }
        targetX = nearest?.x
    }
}
