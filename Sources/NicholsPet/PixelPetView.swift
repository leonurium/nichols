import SwiftUI
import NicholsKernel

/// Renders a `PixelSprite` as crisp squares, with pose expressed as motion rather
/// than alternate artwork.
///
/// Motion comes from integer offsets and row shifts so the artwork stays pixel-
/// aligned at every frame — no half-pixel blur, which is the usual failure mode
/// when scaling drawn shapes instead of a grid.
public struct PixelPetView: View {
    public let species: Species
    public let parameters: PetParameters
    public let isDimmed: Bool

    public init(species: Species, parameters: PetParameters, isDimmed: Bool = false) {
        self.species = species
        self.parameters = parameters
        self.isDimmed = isDimmed
    }

    public var body: some View {
        GeometryReader { proxy in
            if Self.canRender(proxy.size) {
                Canvas { context, size in
                    var ctx = context
                    ctx.withCGContext { cg in
                        cg.setShouldAntialias(false)
                        cg.interpolationQuality = .none
                        cg.setAllowsAntialiasing(false)
                    }
                    draw(into: &ctx, size: size)
                }
            } else {
                // F1.3: never leave an empty region.
                Rectangle().fill(species.palette.body)
            }
        }
        .opacity(isDimmed ? 0.55 : 1)
        .saturation(parameters.saturation)
    }

    public static func canRender(_ size: CGSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width >= 8 && size.height >= 8
    }

    private func draw(into context: inout GraphicsContext, size: CGSize) {
        let sprite = species.pixelSprite
        guard sprite.height > 0, sprite.width > 0, size.height > 0 else { return }

        // Fit the grid so each cell lands on an integer number of device pixels.
        // Height is the constraint: the sprite is 30 rows in a 30 pt slot, so one
        // cell is one point = exactly 2 device pixels at 2x.
        let cell = (size.height / CGFloat(sprite.height)).rounded(.down)
        guard cell >= 1 else { return }
        let artWidth = cell * CGFloat(sprite.width)
        let artHeight = cell * CGFloat(sprite.height)

        // Whole-pixel offsets only: motion moves in cells, not points, so the grid
        // never blurs. Two motions are expressed here because the sprites are a
        // single frame each: a vertical bob (breathing) and a horizontal hop
        // (reaction), both quantised.
        let bobCells = (parameters.bodySquash - 1) * 40
        let bob = (bobCells.rounded()) * cell
        let hop = (parameters.hopCells.rounded()) * cell
        let reaction = (parameters.reactionCells.rounded()) * cell
        let sway = (parameters.swayCells.rounded()) * cell
        let x0 = ((size.width - artWidth) / 2).rounded() + sway
        let y0 = ((size.height - artHeight) / 2).rounded() + bob - hop - reaction

        let tint = species.palette
        // Closed eyes are drawn by skipping the ink cells on the eye rows, which
        // keeps the sprite a single source of truth.
        let eyesClosed = parameters.eyeOpenness <= 0.2

        for (rowIndex, row) in sprite.rows.enumerated() {
            let y = y0 + CGFloat(rowIndex) * cell
            for (colIndex, char) in row.enumerated() {
                guard let role = sprite.palette[char] else { continue }
                if eyesClosed && role == .ink && isEyeRow(rowIndex, sprite: sprite) { continue }

                let x = x0 + CGFloat(colIndex) * cell
                // Align every cell to the device-pixel grid and fill edge to edge,
                // so no anti-aliasing appears between cells. This is what makes the
                // pixels read as hard blocks rather than a smoothed drawing.
                let rect = CGRect(
                    x: (x * 2).rounded() / 2,
                    y: (y * 2).rounded() / 2,
                    width: cell,
                    height: cell
                )
                context.fill(
                    Path(rect.insetBy(dx: -0.25, dy: -0.25)),
                    with: .color(color(for: role, tint: tint))
                )
            }
        }
    }

    /// Eye rows are the ones containing ink surrounded by body, which is how the
    /// sprites are authored. Detecting it here avoids a second eye-closed sprite.
    private func isEyeRow(_ rowIndex: Int, sprite: PixelSprite) -> Bool {
        guard rowIndex < sprite.rows.count else { return false }
        let row = Array(sprite.rows[rowIndex])
        // A single 'k' between body cells is an eye; a run of them is a mouth.
        for (i, c) in row.enumerated() where c == "k" {
            let prev = i > 0 ? row[i - 1] : "."
            let next = i < row.count - 1 ? row[i + 1] : "."
            if prev != "k" && next != "k" { return true }
        }
        return false
    }

    private func color(for role: PixelRole, tint: Species.Palette) -> Color {
        switch role {
        case .body: return tint.body
        case .accent: return tint.accent
        case .ink: return tint.ink
        case .highlight: return tint.body.opacity(0.75)
        }
    }
}
