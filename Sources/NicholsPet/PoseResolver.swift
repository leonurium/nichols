import SwiftUI
import NicholsKernel

/// Maps a `Pose` plus mood/personality into drawable parameters.
public enum PoseResolver {
    public static func parameters(for pose: Pose, personality: Personality) -> PetParameters {
        var p = PetParameters()
        switch pose {
        case .rest:
            p.eyeOpenness = 1
            p.mouthCurve = 0.1
        case .happy:
            p.eyeOpenness = 0.35
            p.mouthCurve = 0.8
            p.tailAngle = 0.9
        case .hungry:
            p.headOffset = CGSize(width: 0, height: 1.2)
            p.eyeOpenness = 0.8
            p.mouthCurve = -0.2
            p.earAngle = -0.25
        case .sleepy:
            p.eyeOpenness = 0.35
            p.mouthCurve = -0.1
            p.headOffset = CGSize(width: 0, height: 0.6)
        case .sleeping:
            p.eyeOpenness = 0
            p.bodySquash = 0.92
            p.showSleepGlyphs = true
            p.tailAngle = 0.1
        case .dirty:
            p.saturation = 0.7
            p.showFly = true
            p.mouthCurve = -0.3
        case .sad:
            p.eyeOpenness = 0.7
            p.mouthCurve = -0.8
            p.earAngle = -0.5
            p.tilt = -8
        case .eating:
            p.headOffset = CGSize(width: 0, height: 1.0)
            p.mouthCurve = 0.5
            p.eyeOpenness = 0.5
        case .pooping:
            p.bodySquash = 0.86
            p.eyeOpenness = 0.45
            p.mouthCurve = -0.1
        case .playing:
            p.bodySquash = 1.08
            p.mouthCurve = 0.9
            p.eyeOpenness = 0.4
            p.tailAngle = 1.1
        }
        return p
    }
}
