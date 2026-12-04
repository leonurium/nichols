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
        // A lying pet: the sprite is flattened and pushed toward the ground rather
        // than standing upright. Sleep is a distinct silhouette, not just closed
        // eyes.
        let lying = parameters.showSleepGlyphs
        let bobCells = (parameters.bodySquash - 1) * 40
        let bob = (bobCells.rounded()) * cell
        let hop = (parameters.hopCells.rounded()) * cell
        let reaction = (parameters.reactionCells.rounded()) * cell
        let sway = (parameters.swayCells.rounded()) * cell
        let x0 = ((size.width - artWidth) / 2).rounded() + sway
        var y0 = ((size.height - artHeight) / 2).rounded() + bob - hop - reaction
        var lyingScaleY: CGFloat = 1
        if lying {
            // Squash vertically and sink: a curled, lying silhouette rather than a
            // standing pet with closed eyes.
            lyingScaleY = 0.46
            y0 = size.height - artHeight * lyingScaleY
        }

        let tint = species.palette
        // Closed eyes are drawn by skipping the ink cells on the eye rows, which
        // keeps the sprite a single source of truth.
        let eyesClosed = parameters.eyeOpenness <= 0.2

        // Walk cycle: the bottom rows (legs) alternate by one cell on each step, so
        // the pet looks like it is striding instead of sliding along the ground.
        let isWalking = parameters.legPhase != 0
        let walkPhase = Int(parameters.legPhase.rounded()) % 2
        let legRowStart = Int(Double(sprite.height) * 0.78)

        // Upright body: sleep is shown by closed eyes and Zzz, not by deforming the
        // silhouette (a squashed pet read as "flattened", not "resting").
        let rowStep = cell
        for (rowIndex, row) in sprite.rows.enumerated() {
            let y = y0 + CGFloat(rowIndex) * rowStep
            for (colIndex, char) in row.enumerated() {
                guard let role = sprite.palette[char] else { continue }
                if eyesClosed, role == .ink, isEyeRow(rowIndex, sprite: sprite) {
                    // A short closed lid rather than a hole where the eye was.
                    let lidHeight = max(cell * 0.45, 1)
                    let lid = CGRect(
                        x: (x0 + CGFloat(colIndex) * cell - cell * 0.5),
                        y: y + (cell - lidHeight) / 2,
                        width: cell * 2,
                        height: lidHeight
                    )
                    context.fill(Path(lid.insetBy(dx: -0.25, dy: -0.25)),
                                 with: .color(color(for: .ink, tint: tint)))
                    continue
                }

                var x = x0 + CGFloat(colIndex) * cell
                if parameters.legPhase != 0, rowIndex >= legRowStart {
                    // A WHOLE cell, not a fraction: at 1 pt cells a 0.35-cell shift
                    // was a third of a point and could not be seen.
                    let isLeftHalf = colIndex < sprite.width / 2
                    let forward = (walkPhase == 0) == isLeftHalf
                    x += (forward ? cell : -cell)
                }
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
    /// A row is an eye row when it holds at least two isolated ink cells, which is
    /// how the sprites are authored (two eyes, or two eyes plus a nose). A single
    /// isolated ink cell is a nose and must not be flattened into a lid.
    private func isEyeRow(_ rowIndex: Int, sprite: PixelSprite) -> Bool {
        guard rowIndex < sprite.rows.count else { return false }
        let row = Array(sprite.rows[rowIndex])
        var isolated = 0
        for (i, c) in row.enumerated() where c == "k" {
            let prev = i > 0 ? row[i - 1] : "."
            let next = i < row.count - 1 ? row[i + 1] : "."
            if prev != "k" && next != "k" { isolated += 1 }
        }
        return isolated >= 2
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
