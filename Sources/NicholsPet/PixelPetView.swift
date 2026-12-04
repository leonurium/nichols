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
            lyingScaleY = 0.62
            y0 = size.height - artHeight * lyingScaleY
        }

        let tint = species.palette
        // Closed eyes are drawn by skipping the ink cells on the eye rows, which
        // keeps the sprite a single source of truth.
        let eyesClosed = parameters.eyeOpenness <= 0.2

        if lying {
            // To the RIGHT of the pet: a 30 pt tall frame has no room to stack
            // marks above the sprite, but it has horizontal space to spare.
            drawSleepMarks(into: &context,
                           x: x0 + artWidth + cell * 0.5,
                           y: cell * 0.5,
                           cell: cell)
        }

        // Walk cycle: the bottom rows (legs) alternate by one cell on each step, so
        // the pet looks like it is striding instead of sliding along the ground.
        let isWalking = parameters.legPhase != 0
        let walkPhase = Int(parameters.legPhase.rounded()) % 2
        let legRowStart = Int(Double(sprite.height) * 0.78)

        // Row step must match the cell height, or squashed rows overlap into a blob.
        let rowStep = cell * lyingScaleY
        for (rowIndex, row) in sprite.rows.enumerated() {
            let y = y0 + CGFloat(rowIndex) * rowStep
            for (colIndex, char) in row.enumerated() {
                guard let role = sprite.palette[char] else { continue }
                if eyesClosed && role == .ink && isEyeRow(rowIndex, sprite: sprite) { continue }

                var x = x0 + CGFloat(colIndex) * cell
                if parameters.legPhase != 0, rowIndex >= legRowStart {
                    // Left and right halves step in opposite directions.
                    let isLeftHalf = colIndex < sprite.width / 2
                    let shift = (walkPhase == 0) == isLeftHalf ? 1.0 : -1.0
                    x += CGFloat(shift) * cell * 0.35
                }
                // Align every cell to the device-pixel grid and fill edge to edge,
                // so no anti-aliasing appears between cells. This is what makes the
                // pixels read as hard blocks rather than a smoothed drawing.
                let rect = CGRect(
                    x: (x * 2).rounded() / 2,
                    y: (y * 2).rounded() / 2,
                    width: cell,
                    height: cell * lyingScaleY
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

    /// Three "Z"s rising to the right. Sized in points, not cells: at cell size they
    /// collapsed to a single unreadable speck above a 30 pt sprite.
    private func drawSleepMarks(into context: inout GraphicsContext,
                                x: CGFloat, y: CGFloat, cell: CGFloat) {
        // Bright blue with a dark edge: white vanished on a midday sky, and a
        // dark-only blue merged with the pet. Two passes gives it contrast on both.
        let zColor = Color(red: 0.45, green: 0.78, blue: 1.0)
        let zEdge = Color(red: 0.10, green: 0.22, blue: 0.45)
        let thickness = max(cell * 1.2, 2.0)
        for index in 0..<3 {
            // Bigger glyphs stepping up-right; the canvas is only 30 pt tall so the
            // first is anchored low and the rest climb toward the top edge.
            let glyph = cell * (2.4 + CGFloat(index) * 1.0)
            let origin = CGPoint(x: x + CGFloat(index) * cell * 3.0,
                                 y: y + CGFloat(2 - index) * cell * 2.4)
            func stroke(_ inset: CGFloat, _ color: Color, _ width: CGFloat) {
                let top = CGRect(x: origin.x - inset, y: origin.y - inset,
                                 width: glyph + inset * 2, height: width)
                let bottom = CGRect(x: origin.x - inset,
                                    y: origin.y + glyph - width + inset,
                                    width: glyph + inset * 2, height: width)
                context.fill(Path(top), with: .color(color))
                context.fill(Path(bottom), with: .color(color))
                var diag = Path()
                diag.move(to: CGPoint(x: origin.x + glyph + inset, y: origin.y - inset))
                diag.addLine(to: CGPoint(x: origin.x - inset, y: origin.y + glyph + inset))
                context.stroke(diag, with: .color(color),
                               style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            stroke(thickness * 0.7, zEdge, thickness * 1.9)   // dark edge
            stroke(0, zColor, thickness)                      // bright fill
        }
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
