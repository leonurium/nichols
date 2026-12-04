import SwiftUI
import NicholsKernel

/// The animatable parameter set that describes the pet at one instant.
/// Poses are values of this struct; the renderer draws from it fresh each frame.
public struct PetParameters: Equatable, Sendable {
    public var bodyScale: CGFloat = 1.0
    public var bodySquash: CGFloat = 1.0
    public var headOffset: CGSize = .zero
    public var earAngle: Double = 0
    public var tailAngle: Double = 0.4
    public var eyeOpenness: CGFloat = 1
    public var mouthCurve: CGFloat = 0
    public var legPhase: Double = 0
    public var tilt: Double = 0
    public var saturation: Double = 1
    /// Upward hop in whole cells, for touch reactions. Quantised so the pixel grid
    /// stays aligned.
    public var hopCells: CGFloat = 0
    /// Extra upward lift in whole cells for a reaction burst.
    public var reactionCells: CGFloat = 0
    /// Sideways sway in whole cells.
    public var swayCells: CGFloat = 0
    public var showSleepGlyphs: Bool = false
    public var showFly: Bool = false

    public init() {}

    public static func resting() -> PetParameters { PetParameters() }
}
