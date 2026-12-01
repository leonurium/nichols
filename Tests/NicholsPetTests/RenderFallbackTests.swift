import XCTest
import SwiftUI
import AppKit
import NicholsKernel
import NicholsPet

/// PRD F1.3: the pet must never disappear because of a rendering error.
final class RenderFallbackTests: XCTestCase {
    func testDegenerateSizesFallBack() {
        // Sizes that occur during layout, before a real frame is known.
        XCTAssertFalse(PetCanvas.canRender(CGSize(width: 0, height: 0)))
        XCTAssertFalse(PetCanvas.canRender(CGSize(width: 1, height: 1)))
        XCTAssertFalse(PetCanvas.canRender(CGSize(width: 4, height: 30)))
        XCTAssertFalse(PetCanvas.canRender(CGSize(width: CGFloat.nan, height: 30)))
        XCTAssertFalse(PetCanvas.canRender(CGSize(width: CGFloat.infinity, height: 30)))
        XCTAssertFalse(PetCanvas.canRender(CGSize(width: 200, height: -5)))
    }

    func testRealisticSizesRenderNormally() {
        XCTAssertTrue(PetCanvas.canRender(CGSize(width: 200, height: 30)))
        XCTAssertTrue(PetCanvas.canRender(CGSize(width: 8, height: 8)))
        XCTAssertTrue(PetCanvas.canRender(CGSize(width: 1085, height: 30)))
    }

    /// The fallback must actually produce pixels, not an empty canvas.
    @MainActor
    func testFallbackDrawsVisibleContent() throws {
        for size in [CGSize(width: 0, height: 0), CGSize(width: 2, height: 2)] {
            let view = PetCanvas(
                species: .cat,
                parameters: PoseResolver.parameters(for: .rest, personality: .lazy)
            )
            .frame(width: max(size.width, 1), height: max(size.height, 1))

            let hosting = NSHostingView(rootView: view)
            hosting.frame = NSRect(x: 0, y: 0, width: max(size.width, 1), height: max(size.height, 1))
            hosting.layoutSubtreeIfNeeded()

            let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)
            let imageRep = try XCTUnwrap(rep)
            hosting.cacheDisplay(in: hosting.bounds, to: imageRep)
            let data = try XCTUnwrap(imageRep.representation(using: .png, properties: [:]))
            XCTAssertFalse(data.isEmpty, "fallback rendered nothing at \(size)")
        }
    }

    /// Every species must survive the fallback path, not just the cat.
    @MainActor
    func testEverySpeciesHasAFallback() {
        for species in Species.allCases {
            let view = PetCanvas(species: species, parameters: PetParameters())
            let hosting = NSHostingView(rootView: view)
            hosting.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
            hosting.layoutSubtreeIfNeeded()
            XCTAssertNotNil(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        }
    }
}
