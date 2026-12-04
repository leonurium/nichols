import XCTest
@testable import NicholsKernel

/// The sky follows the clock, so midnight and noon must look clearly different and
/// the transition must be continuous rather than snapping.
final class SkyPaletteTests: XCTestCase {
    func testNightIsDarkAndDayIsLight() {
        let night = SkyPalette.at(hour: 1)
        let day = SkyPalette.at(hour: 12)
        let nightLuma = night.skyBottom.r + night.skyBottom.g + night.skyBottom.b
        let dayLuma = day.skyBottom.r + day.skyBottom.g + day.skyBottom.b
        XCTAssertLessThan(nightLuma, dayLuma, "night must be darker than midday")
    }

    func testNightFlagIsSetOnlyAtNight() {
        XCTAssertTrue(SkyPalette.at(hour: 0).isNight)
        XCTAssertTrue(SkyPalette.at(hour: 23).isNight)
        XCTAssertFalse(SkyPalette.at(hour: 12).isNight)
        XCTAssertFalse(SkyPalette.at(hour: 9).isNight)
    }

    func testEveryHourProducesValidColours() {
        for hour in stride(from: 0.0, to: 24.0, by: 0.5) {
            let p = SkyPalette.at(hour: hour)
            for c in [p.skyTop, p.skyBottom, p.hillFar, p.hillNear, p.ground, p.foliage] {
                XCTAssertTrue((0...1).contains(c.r), "r out of range at \(hour)")
                XCTAssertTrue((0...1).contains(c.g), "g out of range at \(hour)")
                XCTAssertTrue((0...1).contains(c.b), "b out of range at \(hour)")
            }
        }
    }

    /// The palette must not jump: a one-second change cannot alter it much.
    func testTransitionIsContinuous() {
        for hour in stride(from: 0.0, to: 23.9, by: 0.25) {
            let a = SkyPalette.at(hour: hour)
            let b = SkyPalette.at(hour: hour + 0.02)
            let delta = abs(a.skyBottom.r - b.skyBottom.r)
                + abs(a.skyBottom.g - b.skyBottom.g)
                + abs(a.skyBottom.b - b.skyBottom.b)
            XCTAssertLessThan(delta, 0.08, "sky jumps abruptly at hour \(hour)")
        }
    }

    func testHoursWrapAround() {
        let atMidnight = SkyPalette.at(hour: 0)
        let atTwentyFour = SkyPalette.at(hour: 24)
        XCTAssertEqual(atMidnight.skyTop, atTwentyFour.skyTop)

        let negative = SkyPalette.at(hour: -3)
        XCTAssertEqual(negative.skyTop, SkyPalette.at(hour: 21).skyTop)
    }

    func testMiddayIsBrighterThanDusk() {
        let midday = SkyPalette.at(hour: 12).skyBottom
        let dusk = SkyPalette.at(hour: 18.5).skyBottom
        XCTAssertGreaterThan(midday.r + midday.g + midday.b, dusk.r + dusk.g + dusk.b)
    }
}
