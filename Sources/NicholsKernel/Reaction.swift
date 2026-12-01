import Foundation

/// What the UI should show after an action. Rendering never invents state.
public struct Reaction: Equatable, Sendable {
    public var pose: Pose
    public var mouthCurve: Double
    /// Scripted line key for the bubble. `nil` means the caller decides.
    public var lineKey: LineKey?
    /// True when this action is allowed to consult the AI brain.
    public var allowsModel: Bool
    /// Short-lived pose (eating, pooping, playing) that reverts to `settlePose`.
    public var transientDuration: TimeInterval?
    public var settlePose: Pose

    public init(
        pose: Pose,
        mouthCurve: Double = 0,
        lineKey: LineKey? = nil,
        allowsModel: Bool = false,
        transientDuration: TimeInterval? = nil,
        settlePose: Pose = .rest
    ) {
        self.pose = pose
        self.mouthCurve = mouthCurve
        self.lineKey = lineKey
        self.allowsModel = allowsModel
        self.transientDuration = transientDuration
        self.settlePose = settlePose
    }
}
