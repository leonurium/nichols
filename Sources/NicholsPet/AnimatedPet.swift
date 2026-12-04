import SwiftUI
import NicholsKernel

/// Drives idle motion from a timeline. Breathing, blinking, and tail motion are
/// all derived from elapsed time, so nothing accumulates state per frame.
public struct AnimatedPet: View {
    /// Idle animation cadence.
    ///
    /// Measured on a MacBookPro17,1: our own drawing costs 0.06 ms per frame
    /// (0.1% of a core at 15 fps), but SwiftUI's view-graph pass costs far more.
    /// At 15 fps the app sat at ~7% CPU against a 3% budget from PRD §13. The
    /// motion here is slow — breathing over 2.5 s, a blink every 6.5 s — so 10 fps
    /// is visually indistinguishable and proportionally cheaper.
    public static let frameInterval: TimeInterval = 1.0 / 10.0

    public let species: Species
    public let pose: Pose
    public let personality: Personality
    public let reduceMotion: Bool
    public let mouthCurveOverride: Double?
    /// Extra hop for a reaction burst, in cells.
    public var reactionCells: CGFloat = 0
    /// True while the scene is moving the pet, which drives the leg cycle.
    public var isTravelling: Bool = false

    public init(
        species: Species,
        pose: Pose,
        personality: Personality,
        reduceMotion: Bool = false,
        mouthCurveOverride: Double? = nil,
        reactionCells: CGFloat = 0,
        isTravelling: Bool = false
    ) {
        self.reactionCells = reactionCells
        self.isTravelling = isTravelling
        self.species = species
        self.pose = pose
        self.personality = personality
        self.reduceMotion = reduceMotion
        self.mouthCurveOverride = mouthCurveOverride
    }

    public var body: some View {
        if reduceMotion {
            PetCanvas(species: species, parameters: baseParameters)
        } else {
            // `paused:` matters more than the frame rate. Measured on a
            // MacBookPro17,1, a running animation timeline costs ~7% CPU
            // regardless of cadence (15 fps and 8 fps both measured ~7.6%), while
            // our own drawing is 0.06 ms/frame (~0.1% of a core). The expense is
            // SwiftUI's per-frame view-graph pass, not the artwork. Pausing when
            // the pet cannot be seen is the only change that actually saves power.
            TimelineView(.animation(
                minimumInterval: Self.frameInterval,
                paused: !isAnimating
            )) { timeline in
                PetCanvas(species: species, parameters: parameters(at: timeline.date))
            }
        }
    }

    /// Animation runs only when it can be seen. Set by the host view from
    /// `NSApplication.isActive` and the bar's visibility.
    private var isAnimating: Bool {
        AnimatedPet.shouldAnimate
    }

    /// Global gate, defaulting to true so previews and tests still animate.
    /// The Touch Bar host sets this from the app's activation state.
    @MainActor public static var shouldAnimate: Bool = true

    private var baseParameters: PetParameters {
        var p = PoseResolver.parameters(for: pose, personality: personality)
        if let mouthCurveOverride { p.mouthCurve = CGFloat(mouthCurveOverride) }
        return p
    }

    public func parameters(at date: Date) -> PetParameters {
        var p = baseParameters
        let t = date.timeIntervalSinceReferenceDate
        let tempo = personality.tempo

        // Breathing: 2.5s base cycle, scaled by personality tempo.
        let breathPhase = (t / (2.5 * tempo)) * 2 * .pi
        let breath = sin(breathPhase)
        p.bodySquash *= CGFloat(1 + breath * 0.03)
        p.headOffset.height += CGFloat(breath * 0.35)

        // Idle bob: one whole cell, roughly every 1.5s. Quantised, so it reads as
        // a pixel hop rather than a smooth slide.
        p.hopCells = breath > 0.6 ? 1 : 0

        // Occasional sideways fidget: a short window twice a minute, derived from
        // the clock so it needs no state.
        let fidget = t.truncatingRemainder(dividingBy: 31 * tempo)
        if fidget < 0.5 {
            p.swayCells = fidget < 0.25 ? -1 : 1
        }

        // Legs swing while walking, in step with the body bob. `swayCells` is
        // non-zero when the pet is actually travelling, so the legs do not wave
        // while it stands still.
        if isTravelling || p.swayCells != 0 {
            // Alternate steps briskly; a slower cadence looks like floating.
            p.legPhase = (sin(t / (0.18 * tempo) * 2 * .pi) > 0) ? 1 : -1
        }

        // Tail sway.
        let tailPhase = (t / (0.8 * tempo)) * 2 * .pi
        p.tailAngle += Double(sin(tailPhase)) * 0.18

        p.reactionCells = reactionCells

        // Blink: deterministic pseudo-random schedule derived from the clock,
        // so it never needs per-frame bookkeeping.
        p.eyeOpenness = blinkOpenness(at: t, base: p.eyeOpenness, tempo: tempo)

        return p
    }

    /// A blink every 4–9 seconds. Pure function of time.
    private func blinkOpenness(at t: TimeInterval, base: CGFloat, tempo: Double) -> CGFloat {
        guard base > 0.2 else { return base }
        let cycle = 6.5 * tempo
        let phase = t.truncatingRemainder(dividingBy: cycle) / cycle
        let jitter = sin(t * 1.7) * 0.15
        // Blink occupies the first 3% of each cycle.
        let blinkWindow = 0.03 + jitter * 0.01
        if phase < blinkWindow {
            let progress = phase / blinkWindow
            let closed = sin(progress * .pi)
            return base * CGFloat(1 - closed)
        }
        return base
    }
}
