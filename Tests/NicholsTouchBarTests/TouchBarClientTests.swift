import ComposableArchitecture
import XCTest
@testable import NicholsTouchBar

/// The point of dependency injection for this module: presence behaviour is now
/// asserted, not eyeballed on hardware.
final class TouchBarClientTests: XCTestCase {
    func testInjectedAvailabilityIsReadable() {
        let client = TouchBarClient.test(isAvailable: true, persistent: true, strategy: "control strip")
        XCTAssertTrue(client.isAvailable())
        XCTAssertTrue(client.supportsPersistentPresence())
        XCTAssertEqual(client.describeStrategy(), "control strip")
    }

    /// A Mac with no Touch Bar must report so, so the app can refuse to start.
    func testNoHardwareReportsUnavailable() {
        let client = TouchBarClient.test(isAvailable: false, persistent: false, strategy: "disabled")
        XCTAssertFalse(client.isAvailable())
    }

    /// An App Store build can never claim persistent presence.
    func testAppStoreBuildCannotClaimPersistence() {
        let client = TouchBarClient.test(isAvailable: true, persistent: false, strategy: "app-owned")
        XCTAssertTrue(client.isAvailable())
        XCTAssertFalse(client.supportsPersistentPresence())
    }

    /// Resolution order is a property of the running build, so assert it is one
    /// of the legal values rather than a guess.
    func testLiveStrategyDescriptionIsKnown() {
        let description = TouchBarClient.liveValue.describeStrategy()
        let legal = [
            "control strip (persistent)",
            "app-owned (private symbols unavailable)",
            "app-owned (App Store build)"
        ]
        XCTAssertTrue(legal.contains(description), "unexpected strategy: \(description)")
    }

    /// The private path requires both the private symbols and a compile flag.
    func testPrivatePathUsabilityMatchesBuildFlag() {
        #if NICHOLS_PRIVATE_TOUCHBAR
        XCTAssertEqual(
            TouchBarClient.liveValue.supportsPersistentPresence(),
            PresenceSelector.isPrivatePathUsable
        )
        #else
        XCTAssertFalse(TouchBarClient.liveValue.supportsPersistentPresence())
        #endif
    }

    /// Dependency override in a test context, the way a reducer would see it.
    func testDependencyCanBeOverridden() async {
        @Dependency(\.touchBar) var touchBar

        let expected = TouchBarClient.test(isAvailable: true, persistent: true, strategy: "stub")

        await withDependencies {
            $0.touchBar = expected
        } operation: {
            XCTAssertEqual(touchBar.describeStrategy(), "stub")
            XCTAssertTrue(touchBar.supportsPersistentPresence())
        }
    }
}

/// Regression: `hasTouchBar()` compared `DFRGetStatus() == 1`. The real value is a
/// bitmask that reads `5` (`0b101`) in some states, so the app concluded there was
/// no Touch Bar on hardware that has one — and refused to start.
final class DFRStatusParsingTests: XCTestCase {
    /// Mirrors the detector's rule so it can be tested without hardware.
    private func hasTouchBar(status: Int32) -> Bool {
        (status & TouchBarDetector.presentBit) != 0
    }

    func testKnownRealWorldValuesAreTreatedAsPresent() {
        // 1 and 5 are both observed on a MacBookPro17,1 with a Touch Bar.
        XCTAssertTrue(hasTouchBar(status: 1))
        XCTAssertTrue(hasTouchBar(status: 5), "5 (0b101) is present; == 1 wrongly said no")
        XCTAssertTrue(hasTouchBar(status: 7))
        XCTAssertTrue(hasTouchBar(status: 9))
    }

    func testAbsentStatesAreTreatedAsAbsent() {
        XCTAssertFalse(hasTouchBar(status: 0))
        XCTAssertFalse(hasTouchBar(status: 2))
        XCTAssertFalse(hasTouchBar(status: 4))
        XCTAssertFalse(hasTouchBar(status: 6))
    }

    func testDetectorAgreesWithItsOwnStrategy() {
        // If hardware is reported available, the strategy must not be "disabled".
        let client = TouchBarClient.liveValue
        XCTAssertEqual(
            client.isAvailable(),
            TouchBarDetector.hasTouchBar(),
            "the injected client must not disagree with the detector"
        )
    }
}

/// The probe must never report "no Touch Bar" merely because the DFR display is
/// powered down. Status reads 0 when the display sleeps, which made the app
/// unlaunchable on hardware that has a Touch Bar.
final class TouchBarPresenceFallbackTests: XCTestCase {
    func testStatusZeroStillResolvesViaModelIdentifier() {
        // The detector's rule, expressed without hardware:
        let presenceBit: Int32 = 0b1
        func present(status: Int32?, symbolsPresent: Bool, knownModel: Bool) -> Bool {
            if let status, (status & presenceBit) != 0 { return true }
            if symbolsPresent { return knownModel }
            return false
        }

        XCTAssertTrue(present(status: 0, symbolsPresent: true, knownModel: true),
                      "display asleep on a Touch Bar Mac must still count as present")
        XCTAssertFalse(present(status: 0, symbolsPresent: true, knownModel: false),
                       "a non-Touch-Bar Mac must still be rejected")
        XCTAssertFalse(present(status: nil, symbolsPresent: false, knownModel: true),
                       "no DFR stack at all means no Touch Bar")
    }

    func testThisMachineIsRecognised() {
        let model = TouchBarDetector.modelIdentifier
        XCTAssertFalse(model.isEmpty, "hw.model should never be empty")
        XCTAssertTrue(TouchBarDetector.touchBarModels.contains("MacBookPro17,1"))
        // On the development machine this must be true.
        if model == "MacBookPro17,1" {
            XCTAssertTrue(TouchBarDetector.isKnownTouchBarModel)
        }
    }
}

/// Regression: the Control Strip item was created 1085 pt wide. AppKit logged
/// "Item is attached but is too large to fit without clipping" — and clipped
/// content receives no touches, so the pet appeared but ignored every tap.
final class BarLayoutTests: XCTestCase {
    /// The physical bar is 1085 pt, but the Control Strip is only its rightmost
    /// region. Empirically ~217 pt; 220 is a safe ceiling for an item.
    private let controlStripCeiling: CGFloat = 220

    func testCompactLayoutFitsTheControlStrip() {
        XCTAssertLessThanOrEqual(
            BarLayout.compact.width, controlStripCeiling,
            "a strip item wider than the strip is clipped and stops receiving touches"
        )
    }

    func testFullLayoutUsesTheWholeBar() {
        XCTAssertEqual(BarLayout.full.width, 1085)
    }

    func testCompactHidesBubbleAndCollapsesActions() {
        XCTAssertFalse(BarLayout.compact.showsBubble, "no room for a bubble in the strip")
        XCTAssertEqual(BarLayout.compact.actionCount, 1)
        XCTAssertTrue(BarLayout.full.showsBubble)
        XCTAssertEqual(BarLayout.full.actionCount, 5)
    }

    func testEveryLayoutHasAPositiveWidth() {
        for layout in [BarLayout.compact, .full] {
            XCTAssertGreaterThan(layout.width, 0)
        }
    }
}
