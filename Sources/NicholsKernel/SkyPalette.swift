import Foundation

/// Time-of-day palette for the scene background: a hillside under a sky that runs
/// from night, through dawn, into day, then dusk.
///
/// The colours interpolate continuously with the clock rather than snapping at
/// fixed hours, so the bar shifts gradually the way real light does.
public struct SkyPalette: Equatable, Sendable {
    public struct RGB: Equatable, Sendable {
        public let r: Double
        public let g: Double
        public let b: Double

        public init(_ r: Double, _ g: Double, _ b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }

        /// Linear blend toward another colour.
        public func mixed(with other: RGB, amount: Double) -> RGB {
            let t = min(max(amount, 0), 1)
            return RGB(r + (other.r - r) * t,
                       g + (other.g - g) * t,
                       b + (other.b - b) * t)
        }
    }

    public let skyTop: RGB
    public let skyBottom: RGB
    /// Distant hills, then nearer ones, so there is depth at 30 pt tall.
    public let hillFar: RGB
    public let hillNear: RGB
    /// Ground strip the pet stands on.
    public let ground: RGB
    /// Trees / bushes on the near hill.
    public let foliage: RGB
    /// True while the sky is dark, so foreground details can brighten.
    public let isNight: Bool

    /// Palette for a given hour (0...24).
    public static func at(hour: Double) -> SkyPalette {
        let h = hour.truncatingRemainder(dividingBy: 24)
        // Key frames across the day, interpolated between.
        let frames: [(hour: Double, palette: SkyPalette)] = [
            (0, night), (4.5, night), (6, dawn), (8, morning),
            (12, midday), (16, afternoon), (18.5, dusk), (20.5, night), (24, night)
        ]

        var previous = frames[0]
        for frame in frames {
            if h <= frame.hour {
                if frame.hour == previous.hour { return frame.palette }
                let span = frame.hour - previous.hour
                let t = (h - previous.hour) / span
                return blend(previous.palette, frame.palette, t)
            }
            previous = frame
        }
        return night
    }

    static func blend(_ a: SkyPalette, _ b: SkyPalette, _ t: Double) -> SkyPalette {
        SkyPalette(
            skyTop: a.skyTop.mixed(with: b.skyTop, amount: t),
            skyBottom: a.skyBottom.mixed(with: b.skyBottom, amount: t),
            hillFar: a.hillFar.mixed(with: b.hillFar, amount: t),
            hillNear: a.hillNear.mixed(with: b.hillNear, amount: t),
            ground: a.ground.mixed(with: b.ground, amount: t),
            foliage: a.foliage.mixed(with: b.foliage, amount: t),
            isNight: t < 0.5 ? a.isNight : b.isNight
        )
    }

    public static let night = SkyPalette(
        skyTop: RGB(0.05, 0.07, 0.16),
        skyBottom: RGB(0.11, 0.15, 0.30),
        hillFar: RGB(0.10, 0.14, 0.24),
        hillNear: RGB(0.07, 0.11, 0.18),
        ground: RGB(0.05, 0.08, 0.12),
        foliage: RGB(0.07, 0.13, 0.14),
        isNight: true
    )

    public static let dawn = SkyPalette(
        skyTop: RGB(0.30, 0.34, 0.55),
        skyBottom: RGB(0.95, 0.66, 0.52),
        hillFar: RGB(0.36, 0.38, 0.48),
        hillNear: RGB(0.24, 0.30, 0.34),
        ground: RGB(0.20, 0.26, 0.24),
        foliage: RGB(0.20, 0.32, 0.26),
        isNight: false
    )

    public static let morning = SkyPalette(
        skyTop: RGB(0.44, 0.72, 0.95),
        skyBottom: RGB(0.78, 0.93, 0.99),
        hillFar: RGB(0.45, 0.66, 0.60),
        hillNear: RGB(0.31, 0.55, 0.44),
        ground: RGB(0.30, 0.52, 0.34),
        foliage: RGB(0.26, 0.52, 0.34),
        isNight: false
    )

    public static let midday = SkyPalette(
        skyTop: RGB(0.36, 0.68, 0.98),
        skyBottom: RGB(0.72, 0.90, 1.00),
        hillFar: RGB(0.48, 0.70, 0.62),
        hillNear: RGB(0.32, 0.58, 0.46),
        ground: RGB(0.33, 0.56, 0.36),
        foliage: RGB(0.28, 0.56, 0.36),
        isNight: false
    )

    public static let afternoon = SkyPalette(
        skyTop: RGB(0.42, 0.62, 0.90),
        skyBottom: RGB(0.95, 0.88, 0.72),
        hillFar: RGB(0.50, 0.63, 0.55),
        hillNear: RGB(0.36, 0.53, 0.42),
        ground: RGB(0.36, 0.50, 0.34),
        foliage: RGB(0.32, 0.50, 0.34),
        isNight: false
    )

    public static let dusk = SkyPalette(
        skyTop: RGB(0.24, 0.28, 0.52),
        skyBottom: RGB(0.93, 0.56, 0.42),
        hillFar: RGB(0.30, 0.32, 0.40),
        hillNear: RGB(0.20, 0.24, 0.30),
        ground: RGB(0.16, 0.22, 0.22),
        foliage: RGB(0.16, 0.26, 0.22),
        isNight: false
    )
}
