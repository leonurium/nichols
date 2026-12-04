import SwiftUI
import NicholsKernel

/// A species drawn as a pixel grid.
///
/// The Touch Bar is 30 pt tall and 2x. A 30-row grid with 1 pt cells gives exactly
/// 2 device pixels per cell: chunky, hard-edged pixels with no smoothing, and the
/// only configuration that also fills the bar's full height.
///
/// Sprites are 36 columns x 30 rows, one character per cell, so a new species is a
/// string array rather than drawing code. `PixelArtTests` asserts the geometry.
public struct PixelSprite: Equatable, Sendable {
    public let rows: [String]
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

/// Characters: `b` body, `a` accent (outline/ears/limbs/tail), `k` ink
/// (eyes/nose), `h` highlight (muzzle/belly), `.` transparent.
public enum PixelArt {
    static let palette: [Character: PixelRole] = [
        "b": .body, "a": .accent, "k": .ink, "h": .highlight
    ]

    public static let cat = PixelSprite(
        rows: [
            "....................................",
            "...........a............a...........",
            "...........aaa........aaa...........",
            "...........aaaaa....aaaaa...........",
            "...........aaaaaaaaaaaaaa...........",
            "............aabbbbbbbbbaa...........",
            "...........aabbbbbbbbbbbaa..........",
            "..........aabbbbbbbbbbbbbaa.........",
            "..........abbbkkhbbbbkkhbba.........",
            "..........abbbbbbbbbbbbbbba.........",
            "..........abbbbbbbkkbbbbbba.........",
            "..........aabbbbbbbbbbbbbaa.........",
            "...........aabbbbhhhhbbbaa..........",
            "............aabbbbbbbbbaa...........",
            ".............aaaaaaaaaaa..aa........",
            "..............aaaaaaaaa.....a.......",
            ".............aabbbbbbbaa....a.......",
            "............aabbbbbbbbbaa..a........",
            "............abbbbbbbbbbba.a.........",
            "............abbbbbbbbbbbaa..........",
            "............abbbbbbbbbbba...........",
            "............aabbbbbbbbbaa...........",
            ".............aabbbbbbbaa............",
            ".............aaaaaaaaaaa............",
            ".............aaa.....aaa............",
            ".............aaa.....aaa............",
            ".............aaa.....aaa............",
            "....................................",
            "....................................",
            "...................................."
        ],
        palette: palette
    )

    public static let dog = PixelSprite(
        rows: [
            "....................................",
            "....................................",
            "....................................",
            "............aaaaaaaaaaaaa...........",
            "...........aabbbbbbbbbbbaa..........",
            "..........aabbbbbbbbbbbbbaa.........",
            ".......aaaabbbbbbbbbbbbbbbaaaa......",
            "......aaaabbbbbbbbbbbbbbbbbaaaa.....",
            "......aaaabbbbkkhbbbbkkhbbbaaaa.....",
            "......aaaabbbbbbbbbbbbbbbbbaaaa.....",
            "......aaaabbbbbbbbbbbbbbbbbaaaa.....",
            "......aaaaabbbbbhhhhhbbbbbaaaaa.....",
            ".......aa.aabbbhhhkkhhbbbaa.aa......",
            "...........aabbhhhhhhhbbaa..........",
            "............aaaahhhhhaaaa...........",
            "............aaaaaaaaaaaaa...........",
            "...........aabbbbbbbbbbbaa....a.....",
            "..........aabbbbbbbbbbbbbaa..a......",
            "..........abbbbbbbbbbbbbbba.a.......",
            "..........abbbbbbbbbbbbbbba.........",
            "..........abbbbbbbbbbbbbbba.........",
            "..........aabbbbbbbbbbbbbaa.........",
            "...........aabbbbbbbbbbbaa..........",
            "............aaaaaaaaaaaaa...........",
            "............aaaa.....aaaa...........",
            "............aaaa.....aaaa...........",
            "............aaaa.....aaaa...........",
            "....................................",
            "....................................",
            "...................................."
        ],
        palette: palette
    )

    public static let capybara = PixelSprite(
        rows: [
            "....................................",
            "....................................",
            "....................................",
            "....................................",
            "....................................",
            "..........aa.............aa.........",
            "....................................",
            ".......aaaaaaaaaaaaaaaaaaaaa........",
            "......aabbbbbbbbbbbbbbbbbbbaa.......",
            ".....aabbbbbbbbbbbbbbbbbbbbbaa......",
            "....aabbbbbbkkhbbbbbbbbkkhbbbaa.....",
            "....abbbbbbbbbbbbbbbbbbbbbbbbba.....",
            "....abhhhhbbbbbbbbbbbbbbbbbbbba.....",
            "....ahhhhhhbbbbbbbbbbbbbbbbbbba.....",
            "....hhhkhhhhbbbbbbbbbbbbbbbbbaa.....",
            ".....hhhhhhbbbbbbbbbbbbbbbbbaa......",
            "......hhhhbbbbbbbbbbbbbbbbbaa.......",
            ".......aaaaaaaaaaaaaaaaaaaaa........",
            "........aabbbbbbbbbbbbbbbbaa........",
            ".......aabbbbbbbbbbbbbbbbbbaa.......",
            ".......abbbbbbbbbbbbbbbbbbbba.......",
            ".......abbbbbbbbbbbbbbbbbbbba.......",
            ".......aabbbbbbbbbbbbbbbbbbaa.......",
            "........aabbbbbbbbbbbbbbbbaa........",
            ".........aaaaaaaaaaaaaaaaaa.........",
            "..........aaaaa.......aaaaa.........",
            "..........aaaaa.......aaaaa.........",
            "..........aaaaa.......aaaaa.........",
            "....................................",
            "...................................."
        ],
        palette: palette
    )

    public static let bear = PixelSprite(
        rows: [
            "............aa..........aa..........",
            "...........abba........abba.........",
            "..........abbbba......abbbba........",
            ".........abbbbbba....abbbbbba.......",
            "..........abbbba......abbbba........",
            "...........aaaaaaaaaaaaaaaa.........",
            "..........aabbbbbbbbbbbbbaa.........",
            ".........aabbbbbbbbbbbbbbbaa........",
            "........aabbbbbbbbbbbbbbbbbaa.......",
            "........abbbbbkkhbbbbkkhbbbba.......",
            "........abbbbbbbbbbbbbbbbbbba.......",
            "........abbbbbbbbbbbbbbbbbbba.......",
            "........abbbbbbbhhhhhhbbbbbba.......",
            "........aabbbbbhhhkkhhhbbbbaa.......",
            ".........aabbbbhhhhhhhhbbbaa........",
            "..........aabbbbhhhhhhbbbaa.........",
            "...........aaaaaaaaaaaaaaa..........",
            "..........aabbbbbbbbbbbbbaa.........",
            ".........aabbbbbbbbbbbbbbbaa........",
            ".........abbbbbbbbbbbbbbbbba........",
            ".........abbbbbbbbbbbbbbbbba........",
            ".........aabbbbbbbbbbbbbbbaa........",
            "..........aabbbbbbbbbbbbbaa.........",
            "..........aaaaaaaaaaaaaaaaa.........",
            "..........aaaaaa.....aaaaaa.........",
            "..........aaaaaa.....aaaaaa.........",
            "..........aaaaaa.....aaaaaa.........",
            "..........aaaaaa.....aaaaaa.........",
            "....................................",
            "...................................."
        ],
        palette: palette
    )

    public static let monkey = PixelSprite(
        rows: [
            "....................................",
            "....................................",
            "..............aaaaaaaaa.............",
            ".............aabbbbbbbaa............",
            "............aabbbbbbbbbaa...........",
            "...........aabbbbbbbbbbbaa..........",
            "........a.aabbbbbbbbbbbbbaa.a.......",
            ".......aaaabbbbbbbbbbbbbbbaaaa......",
            "......aaaaabbbkkhbbbbkkhbbaaaaa.....",
            "......aaaaabbbbbhhhhhbbbbbaaaaa.....",
            "......aaaaaabbbhhhhhhhbbbaaaaaa.....",
            "......aaaaaaabhhhhhhhhhbaaaaaaa.....",
            ".......aaa..ahhhhhkhhhhha..aaa......",
            "........a....ahhhhhhhhha....a.......",
            "..............ahhhhhhha.............",
            "............aaaaaaaaaaaaa...a.......",
            "...........aabbbbbbbbbbbaa...a......",
            "..........aabbbbbbbbbbbbbaa...a.....",
            "..........abbbbbbbbbbbbbbba...a.....",
            "..........abbbbbbbbbbbbbbba..a......",
            "..........abbbbbbbbbbbbbbba.a.......",
            "..........aabbbbbbbbbbbbbaa.........",
            "...........aabbbbbbbbbbbaa..........",
            "............aaaaaaaaaaaaa...........",
            "............aaaa.....aaaa...........",
            "............aaaa.....aaaa...........",
            "............aaaa.....aaaa...........",
            "....................................",
            "....................................",
            "...................................."
        ],
        palette: palette
    )

    public static let rat = PixelSprite(
        rows: [
            "...........a.............a..........",
            "..........aba...........aba.........",
            ".........abbba.........abbba........",
            "........abbbbba.......abbbbba.......",
            "........abbbbba.......abbbbba.......",
            ".........abbba.aaaaaaa.abbba........",
            "..........aba.aabbbbbaa.aba.........",
            "...........a.aabbbbbbbaa.a..........",
            "............aabbbbbbbbbaa...........",
            "...........aabbkkhbbbkkhaa..........",
            "...........aabbbbbbbbbbbaa..........",
            "............hhhhbbbbbbbaa...........",
            "...........khhhhhbbbbbaa............",
            "............hhhhbbbbbaa.............",
            "...............aaaaaaa..............",
            "..............aaaaaaaaa.............",
            ".............aabbbbbbbaa............",
            "............aabbbbbbbbbaa..aa.......",
            "............abbbbbbbbbbba.a.a.......",
            "............aabbbbbbbbbaaa..........",
            ".............aabbbbbbbaa............",
            ".............aaaaaaaaaaa............",
            ".............aaa.....aaa............",
            ".............aaa.....aaa............",
            ".............aaa.....aaa............",
            ".............aaa.....aaa............",
            "....................................",
            "....................................",
            "....................................",
            "...................................."
        ],
        palette: palette
    )
}
