import XCTest
import NicholsKernel
import NicholsPet

/// The sprites are hand-authored strings, so their shape must be asserted or a
/// stray character silently shifts a whole face. This caught several real defects
/// during authoring (ragged rows, ears off the grid edge).
final class PixelArtTests: XCTestCase {
    // Full-body sprites: 36 cells wide, 30 rows tall, so one cell is exactly one
    // point in the 30 pt bar (2 device px at 2x).
    private let expectedWidth = 36
    private let expectedHeight = 30

    func testEverySpeciesHasAWellFormedSprite() {
        for species in Species.allCases {
            let sprite = species.pixelSprite
            XCTAssertEqual(sprite.height, expectedHeight, "\(species) row count")
            for (index, row) in sprite.rows.enumerated() {
                XCTAssertEqual(
                    row.count, expectedWidth,
                    "\(species) row \(index) is \(row.count) cells: \"\(row)\""
                )
            }
        }
    }

    /// An unknown character would be silently dropped, losing part of a face.
    func testEveryCharacterIsInThePalette() {
        for species in Species.allCases {
            let sprite = species.pixelSprite
            for (index, row) in sprite.rows.enumerated() {
                for char in row where char != "." {
                    XCTAssertNotNil(
                        sprite.palette[char],
                        "\(species) row \(index) uses '\(char)' which has no palette role"
                    )
                }
            }
        }
    }

    /// Artwork must not touch the grid edge, or the body is clipped when drawn.
    func testSpritesDoNotTouchTheLeftOrRightEdge() {
        for species in Species.allCases {
            for (index, row) in species.pixelSprite.rows.enumerated() {
                let cols = Array(row)
                XCTAssertEqual(cols.first, ".", "\(species) row \(index) touches the left edge")
                XCTAssertEqual(cols.last, ".", "\(species) row \(index) touches the right edge")
            }
        }
    }

    func testEachSpeciesHasTwoEyes() {
        for species in Species.allCases {
            let inkCount = species.pixelSprite.rows
                .joined()
                .filter { $0 == "k" }
                .count
            XCTAssertGreaterThanOrEqual(inkCount, 2, "\(species) needs at least two ink cells")
        }
    }

    /// The six silhouettes must not be identical, or the species feature is a lie.
    func testSpeciesAreVisuallyDistinct() {
        var seen = Set<String>()
        for species in Species.allCases {
            let signature = species.pixelSprite.rows.joined()
            XCTAssertFalse(seen.contains(signature), "\(species) is identical to another species")
            seen.insert(signature)
        }
        XCTAssertEqual(seen.count, Species.allCases.count)
    }

    func testAllSixSpeciesExist() {
        XCTAssertEqual(
            Set(Species.allCases.map(\.rawValue)),
            ["cat", "dog", "capybara", "bear", "monkey", "rat"]
        )
    }

    /// New species must survive a save/load cycle, since species is persisted.
    func testEverySpeciesRoundTripsThroughCoding() throws {
        for species in Species.allCases {
            let data = try JSONEncoder().encode(species)
            let decoded = try JSONDecoder().decode(Species.self, from: data)
            XCTAssertEqual(decoded, species)
        }
    }
}
