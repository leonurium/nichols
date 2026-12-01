import XCTest
import NicholsKernel
import NicholsPet

/// PRD §13 sets a 3% CPU budget. Measurement showed a running SwiftUI animation
/// timeline costs ~7% regardless of frame rate, while our drawing is 0.06 ms/frame.
/// The gate is therefore what keeps the app within budget.
@MainActor
final class AnimationGateTests: XCTestCase {
    func testGateDefaultsToAnimating() {
        // Previews, snapshot rendering, and tests must still animate.
        XCTAssertTrue(AnimatedPet.shouldAnimate)
    }

    func testFrameIntervalStaysWithinDesignRange() {
        // design.md specifies 12–15 fps; 10 is the measured compromise.
        let fps = 1.0 / AnimatedPet.frameInterval
        XCTAssertGreaterThanOrEqual(fps, 8, "below 8 fps the breathing looks stepped")
        XCTAssertLessThanOrEqual(fps, 15)
    }

    func testStaticParametersAreTimeIndependent() {
        let pet = AnimatedPet(species: .cat, pose: .rest, personality: .lazy)
        let a = pet.parameters(at: Date(timeIntervalSinceReferenceDate: 1000))
        let b = pet.parameters(at: Date(timeIntervalSinceReferenceDate: 1000))
        XCTAssertEqual(a, b, "parameters(at:) must be a pure function of time")
    }

    func testBreathingActuallyChangesOverTime() {
        let pet = AnimatedPet(species: .cat, pose: .rest, personality: .lazy)
        let early = pet.parameters(at: Date(timeIntervalSinceReferenceDate: 1000))
        // A quarter of the 2.5s breathing cycle later.
        let later = pet.parameters(at: Date(timeIntervalSinceReferenceDate: 1000.625))
        XCTAssertNotEqual(early.bodySquash, later.bodySquash, "animation must actually move")
    }
}
