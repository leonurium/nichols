import SwiftUI
import NicholsKernel

/// A species drawn as a pixel grid.
///
/// The Touch Bar is 30 pt tall and 2x, so a 20-row grid gives exactly 3 device
/// pixels per cell — the only size that lands on integer pixels at this height.
/// Each sprite is a fixed set of strings, one character per cell, which makes the
/// artwork reviewable in a text diff rather than buried in drawing code.
///
/// Sprites are exactly 20 characters wide and 20 rows tall. `PixelArtTests` asserts
/// that, and `make sprites` renders them for visual review.
public struct PixelSprite: Equatable, Sendable {
    public let rows: [String]
    /// Maps a character to a role. Unknown characters are transparent.
    public let palette: [Character: PixelRole]

    public init(rows: [String], palette: [Character: PixelRole]) {
        self.rows = rows
        self.palette = palette
    }

    public var width: Int { rows.map(\.count).max() ?? 0 }
    public var height: Int { rows.count }
}

public enum PixelRole: Sendable {
    case body
    case accent
    case ink
    case highlight
}

public extension Species {
    var pixelSprite: PixelSprite {
        switch self {
        case .cat: return PixelArt.cat
        case .dog: return PixelArt.dog
        case .capybara: return PixelArt.capybara
        case .bear: return PixelArt.bear
        case .monkey: return PixelArt.monkey
        case .rat: return PixelArt.rat
        }
    }
}

/// Sprite definitions.
///
/// Characters: `b` body, `a` accent (ears/outline/limbs), `k` ink (eyes/nose),
/// `h` highlight (muzzle/belly), `.` transparent.
///
/// Every sprite occupies rows 3–17 so there is vertical room for the idle bob
/// without clipping, and is horizontally centred in the 20-wide grid.
public enum PixelArt {
    static let palette: [Character: PixelRole] = [
        "b": .body, "a": .accent, "k": .ink, "h": .highlight
    ]

    /// Pointed ears, big round head, curled tail. Reads as a cat in silhouette.
    public static let cat = PixelSprite(
        rows: [
            "....................",
            "....................",
            "...aa..........aa...",
            "..aaaa........aaaa..",
            "..aaaaa......aaaaa..",
            "..aaaaaa....aaaaaa..",
            "..aaaaaaaaaaaaaaaa..",
            ".aabbbbbbbbbbbbbbaa.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbkbbbbbbbbbbkbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbhhbbkkbbhhbbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbbbbbbbbbbbbbba.",
            "..abbbbbbbbbbbbbba..",
            "..aabbbbbbbbbbbbaa..",
            "....aaaaaaaaaaaa....",
            "....................",
            "....................",
            "...................."
        ],
        palette: palette
    )

    /// Floppy ears hanging past the jaw, broader head, short upright tail.
    public static let dog = PixelSprite(
        rows: [
            "....................",
            "....................",
            "..aaaaaaaaaaaaaaaa..",
            ".aabbbbbbbbbbbbbbaa.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbkbbbbbbbbkbbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".aabbbbbbbbbbbbbbaa.",
            ".aabbbbhhhhhhhhbbaa.",
            "..abbbhhhhhhhhhbba..",
            "..abbbbbbkkbbbbbba..",
            "..aabbbbbbbbbbbbaa..",
            "....aaaaaaaaaaaa....",
            "....................",
            "....................",
            "....................",
            "....................",
            "...................."
        ],
        palette: palette
    )

    /// Long low body, tiny ears high on the skull, blunt muzzle, no tail.
    public static let capybara = PixelSprite(
        rows: [
            "....................",
            "....................",
            "....................",
            "..a..............a..",
            "..aa............aa..",
            "..aaaaaaaaaaaaaaaa..",
            ".aabbbbbbbbbbbbbbaa.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbkbbbbbbbbbbkbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbbhhhhhhhhhbbba.",
            ".abbbhhhkkkkkkhhbba.",
            ".abbbbhhhhhhhhhbbba.",
            ".abbbbbbbbbbbbbbbba.",
            "..aabbbbbbbbbbbbaa..",
            "....aaaaaaaaaaaa....",
            "....................",
            "....................",
            "....................",
            "...................."
        ],
        palette: palette
    )

    /// Round ears on top, heavy brow, wide muzzle, stocky body.
    public static let bear = PixelSprite(
        rows: [
            "....................",
            "..aaa..........aaa..",
            ".aaaaa........aaaaa.",
            ".aaaaaa......aaaaaa.",
            ".aaaaaaaaaaaaaaaaaa.",
            ".aabbbbbbbbbbbbbbaa.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbkbbbbbbbbbbkbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbbhhhhhhhhhbbba.",
            ".abbbhhhhkkkkhhhbba.",
            ".abbbbhhhhhhhhhbbba.",
            ".abbbbbbbbbbbbbbbba.",
            ".abbbbbbbbbbbbbbbba.",
            "..aabbbbbbbbbbbbaa..",
            "....aaaaaaaaaaaa....",
            "....................",
            "....................",
            "....................",
            "...................."
        ],
        palette: palette
    )

    /// Ears set wide at the sides, pale face patch, long curled tail.
    public static let monkey = PixelSprite(
        rows: [
            "....................",
            "....................",
            "..aaaa........aaaa..",
            ".abbbaa......aabbba.",
            ".abbbaa......aabbba.",
            ".aaaaabbbbbbbbaaaaa.",
            "..abbbbbbbbbbbbbba..",
            "..abbbbbbbbbbbbbba..",
            "..abbkbbbbbbbbkbba..",
            "..abbbhhhhhhhhbbba..",
            "..abbbhkkkkkkhbbba..",
            "..abbbhhhhhhhhbbba..",
            "..abbbbbbbbbbbbbba..",
            "..abbbbbbbbbbbbbba..",
            "...aabbbbbbbbbbaa...",
            "....aaaaaaaaaaaa.aa.",
            "................aba.",
            "................aab.",
            ".................aa.",
            "...................."
        ],
        palette: palette
    )

    /// Big round ears, pointed snout, thin curling tail. Smallest silhouette.
    public static let rat = PixelSprite(
        rows: [
            "....................",
            "....................",
            "..aaaa........aaaa..",
            ".abbbba......abbbba.",
            ".abbbba......abbbba.",
            ".aaaaabbbbbbbbaaaaa.",
            "...abbbbbbbbbbbba...",
            "...abbbbbbbbbbbba...",
            "...abbkbbbbbbkbba...",
            "...abbbbbbbbbbbba...",
            "....abbbhkkhbbba....",
            "....abbbbbbbbbba....",
            "....aabbbbbbbbaa....",
            "......aaaaaaaa...aa.",
            "................aba.",
            "...............ab...",
            "................a...",
            "....................",
            "....................",
            "...................."
        ],
        palette: palette
    )
}
