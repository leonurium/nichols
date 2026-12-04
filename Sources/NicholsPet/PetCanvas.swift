import SwiftUI
import NicholsKernel

/// Draws a species inside a unit-ish box. The caller sizes the canvas; this
/// scales so the pet is always 24 pt tall with 1 pt optics on each side.
///
/// PRD F1.3: the pet must never disappear because of a rendering error. A
/// degenerate canvas (zero or non-finite size, which happens during layout) is
/// detected and replaced by a simple always-drawable silhouette, so the Touch Bar
/// region never becomes an empty hole.
public struct PetCanvas: View {
    public let species: Species
    public let parameters: PetParameters
    public let isDimmed: Bool

    public init(species: Species, parameters: PetParameters, isDimmed: Bool = false) {
        self.species = species
        self.parameters = parameters
        self.isDimmed = isDimmed
    }

    public var body: some View {
        PixelPetView(species: species, parameters: parameters, isDimmed: isDimmed)
            .overlay {
                // Keep the degenerate-size guard: the pixel renderer has its own,
                // this preserves the tappable frame either way.
                GeometryReader { proxy in
                    if !Self.canRender(proxy.size) {
                        fallbackFrame
                    }
                }
            }
        // No fixed size: the caller decides. A hardcoded 200x30 was clipped by the
        // 140pt compact slot and sat left-aligned, which read as "cropped and off
        // centre". Letting the parent size it means the artwork always centres.
        .opacity(isDimmed ? 0.55 : 1)
        .saturation(parameters.saturation)
    }

    /// Below this the artwork cannot be drawn legibly; the fallback is used.
    public static func canRender(_ size: CGSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width >= 8 && size.height >= 8
    }

    /// A crude but always-drawable silhouette. Its job is to prove the pet is
    /// present, not to look good.
    private var fallbackFrame: some View {
        Canvas { context, size in
            let w = max(size.width, 1)
            let h = max(size.height, 1)
            let unit = max(min(w, h), 1)
            let body = CGRect(
                x: w / 2 - unit * 0.30,
                y: h / 2 - unit * 0.30,
                width: unit * 0.60,
                height: unit * 0.60
            )
            context.fill(Path(ellipseIn: body), with: .color(species.palette.body))

            let eyeR = max(unit * 0.05, 0.6)
            for side in [-1.0, 1.0] {
                let cx = body.midX + CGFloat(side) * unit * 0.12
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - eyeR, y: body.midY - eyeR,
                                           width: eyeR * 2, height: eyeR * 2)),
                    with: .color(species.palette.ink)
                )
            }
        }
    }
}

/// All species are drawn in a fixed 32 × 24 design space, then transformed to
/// fit the actual canvas. Working in design units keeps the proportions sane
/// and makes the silhouettes readable at 24 pt.
struct SpeciesRenderer {
    let species: Species
    let parameters: PetParameters
    let size: CGSize

    private enum Design {
        static let width: CGFloat = 32
        static let height: CGFloat = 24
    }

    private var bodyColor: Color { species.palette.body }
    private var accentColor: Color { species.palette.accent }
    private var inkColor: Color { species.palette.ink }

    /// Fit the design space into the canvas, preserving aspect, centered.
    private var fit: CGAffineTransform {
        let sx = size.width / Design.width
        let sy = size.height / Design.height
        let s = min(sx, sy)
        let dx = (size.width - Design.width * s) / 2
        let dy = (size.height - Design.height * s) / 2
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: s, y: s)
    }

    func draw(into context: inout GraphicsContext) {
        var ctx = context
        ctx.concatenate(fit)

        // Bone transform: squash + head bob + tilt around the design center.
        var body = CGAffineTransform.identity
        let cx = Design.width / 2
        let cy = Design.height / 2

        if parameters.tilt != 0 {
            ctx.translateBy(x: cx, y: cy)
            ctx.rotate(by: .degrees(parameters.tilt))
            ctx.translateBy(x: -cx, y: -cy)
        }

        let squash = parameters.bodySquash
        body = body.translatedBy(x: 0, y: cy * (1 - squash))
        body = body.scaledBy(x: 1, y: squash)

        var part = ctx
        part.concatenate(body)

        // Slight head bob applies only to the head group.
        var headCtx = part
        headCtx.translateBy(x: parameters.headOffset.width * 0.5,
                            y: -parameters.headOffset.height * 0.5)

        switch species {
        case .cat: drawCat(body: &part, head: &headCtx)
        case .dog: drawDog(body: &part, head: &headCtx)
        case .capybara: drawCapybara(body: &part, head: &headCtx)
        // The pixel renderer is used for these; the vector path only needs a
        // drawable fallback so previews and snapshots never crash.
        case .bear, .monkey, .rat: drawCapybara(body: &part, head: &headCtx)
        }

        if parameters.showSleepGlyphs { drawSleepGlyphs(into: &headCtx) }
        if parameters.showFly { drawFly(into: &part) }
    }

    // MARK: - Cat

    private func drawCat(body: inout GraphicsContext, head: inout GraphicsContext) {
        // Tail: long, curls up behind the body.
        let tailBase = CGPoint(x: 24.5, y: 12)
        var tail = Path()
        tail.move(to: tailBase)
        tail.addCurve(
            to: CGPoint(x: 29.5, y: 5.0),
            control1: CGPoint(x: 29.0, y: 12.5),
            control2: CGPoint(x: 31.0, y: 8.0)
        )
        body.stroke(tail, with: .color(bodyColor),
                    style: StrokeStyle(lineWidth: 2.0, lineCap: .round))

        // Body: sits behind the head, offset right and down.
        let bodyRect = CGRect(x: 13.0, y: 11.0, width: 12.5, height: 9.5)
        body.fill(Path(roundedRect: bodyRect, cornerRadius: 4.2), with: .color(bodyColor))

        // Ears (behind head, so drawn first in the head group).
        let headCenter = CGPoint(x: 10.5, y: 12.5)
        let headR: CGFloat = 6.6

        for side in [-1.0, 1.0] {
            let rootX = headCenter.x + CGFloat(side) * headR * 0.52
            let tipX = rootX + CGFloat(side) * 1.1 + CGFloat(parameters.earAngle) * 4 * CGFloat(side)
            var ear = Path()
            ear.move(to: CGPoint(x: rootX - 2.4, y: headCenter.y - headR * 0.45))
            ear.addLine(to: CGPoint(x: tipX, y: headCenter.y - headR - 3.2))
            ear.addLine(to: CGPoint(x: rootX + 2.4, y: headCenter.y - headR * 0.45))
            ear.closeSubpath()
            head.fill(ear, with: .color(accentColor))
        }

        // Head.
        head.fill(Path(ellipseIn: CGRect(x: headCenter.x - headR, y: headCenter.y - headR,
                                         width: headR * 2, height: headR * 2)),
                  with: .color(bodyColor))

        // Whisker stubs on the muzzle side.
        var whisker = Path()
        whisker.move(to: CGPoint(x: headCenter.x - 2.0, y: headCenter.y + 1.6))
        whisker.addLine(to: CGPoint(x: headCenter.x - 5.0, y: headCenter.y + 2.8))
        head.stroke(whisker, with: .color(inkColor.opacity(0.35)),
                    style: StrokeStyle(lineWidth: 0.35, lineCap: .round))

        drawFace(center: headCenter, radius: headR, eyeSpacing: 2.5, into: &head)
    }

    // MARK: - Dog

    private func drawDog(body: inout GraphicsContext, head: inout GraphicsContext) {
        // Short wagging tail.
        let tailBase = CGPoint(x: 25.0, y: 11.5)
        var tail = Path()
        tail.move(to: tailBase)
        tail.addQuadCurve(
            to: CGPoint(x: 28.8, y: 8.0 - CGFloat(parameters.tailAngle) * 2.0),
            control: CGPoint(x: 28.3, y: 10.8)
        )
        body.stroke(tail, with: .color(bodyColor),
                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

        // Broader body.
        let bodyRect = CGRect(x: 13.5, y: 10.0, width: 12.5, height: 10.5)
        body.fill(Path(roundedRect: bodyRect, cornerRadius: 5.0), with: .color(bodyColor))

        let headCenter = CGPoint(x: 10.5, y: 12.5)
        let headR: CGFloat = 6.0

        // Floppy ears hanging on both sides.
        for side in [-1.0, 1.0] {
            let x = headCenter.x + CGFloat(side) * headR * 0.72
            let ear = Path(roundedRect: CGRect(x: x - 1.8, y: headCenter.y - headR * 0.5,
                                               width: 3.6, height: 8.2),
                           cornerRadius: 1.8)
            head.fill(ear, with: .color(accentColor))
        }

        head.fill(Path(ellipseIn: CGRect(x: headCenter.x - headR, y: headCenter.y - headR,
                                         width: headR * 2, height: headR * 2)),
                  with: .color(bodyColor))

        // Muzzle patch.
        head.fill(
            Path(ellipseIn: CGRect(x: headCenter.x - 3.0, y: headCenter.y + 1.1, width: 6.0, height: 4.2)),
            with: .color(accentColor.opacity(0.55))
        )

        drawFace(center: headCenter, radius: headR, eyeSpacing: 2.5, into: &head)
    }

    // MARK: - Capybara

    private func drawCapybara(body: inout GraphicsContext, head: inout GraphicsContext) {
        // No visible tail. Long horizontal body, highest body-to-head ratio.
        let bodyRect = CGRect(x: 11.0, y: 10.6, width: 17.5, height: 10.0)
        body.fill(Path(roundedRect: bodyRect, cornerRadius: 4.6), with: .color(bodyColor))

        let headCenter = CGPoint(x: 8.0, y: 12.0)
        let headW: CGFloat = 10.0
        let headH: CGFloat = 9.0

        // Tiny ears on top.
        for side in [-1.0, 1.0] {
            let x = headCenter.x + CGFloat(side) * headW * 0.30
            let ear = Path(ellipseIn: CGRect(x: x - 1.1, y: headCenter.y - headH * 0.55 - 0.5,
                                             width: 2.2, height: 2.0))
            head.fill(ear, with: .color(accentColor))
        }

        // Blocky head.
        let headRect = CGRect(x: headCenter.x - headW / 2, y: headCenter.y - headH / 2,
                              width: headW, height: headH)
        head.fill(Path(roundedRect: headRect, cornerRadius: 3.4), with: .color(bodyColor))

        // Square muzzle jutting left.
        let muzzleRect = CGRect(x: headRect.minX - 1.4, y: headCenter.y + 0.4, width: 4.2, height: 3.4)
        head.fill(Path(roundedRect: muzzleRect, cornerRadius: 1.4), with: .color(accentColor))

        drawFace(center: CGPoint(x: headCenter.x + 0.5, y: headCenter.y),
                 radius: headH * 0.5, eyeSpacing: 2.1, into: &head)
    }

    // MARK: - Shared face

    private func drawFace(
        center: CGPoint,
        radius: CGFloat,
        eyeSpacing: CGFloat,
        into context: inout GraphicsContext
    ) {
        let eyeY = center.y - radius * 0.12
        let eyeR: CGFloat = 0.95
        let openness = parameters.eyeOpenness

        if openness > 0.18 {
            for side in [-1.0, 1.0] {
                let cx = center.x + side * eyeSpacing
                let h = max(eyeR * 2 * openness, eyeR * 0.5)
                let rect = CGRect(x: cx - eyeR, y: eyeY - h / 2, width: eyeR * 2, height: h)
                context.fill(Path(ellipseIn: rect), with: .color(inkColor))
            }
        } else {
            for side in [-1.0, 1.0] {
                let cx = center.x + side * eyeSpacing
                var arc = Path()
                arc.move(to: CGPoint(x: cx - 1.1, y: eyeY))
                arc.addQuadCurve(to: CGPoint(x: cx + 1.1, y: eyeY),
                                 control: CGPoint(x: cx, y: eyeY + 1.0))
                context.stroke(arc, with: .color(inkColor),
                               style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            }
        }

        // Nostril dot.
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - 0.4, y: center.y + radius * 0.28, width: 0.8, height: 0.7)),
            with: .color(inkColor.opacity(0.65))
        )

        // Mouth: a small curve whose bend encodes mood.
        let mouthY = center.y + radius * 0.52
        let halfW: CGFloat = 1.5
        var mouth = Path()
        mouth.move(to: CGPoint(x: center.x - halfW, y: mouthY))
        mouth.addQuadCurve(
            to: CGPoint(x: center.x + halfW, y: mouthY),
            control: CGPoint(x: center.x, y: mouthY + CGFloat(parameters.mouthCurve) * 1.4)
        )
        context.stroke(mouth, with: .color(inkColor),
                       style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
    }

    private func drawSleepGlyphs(into context: inout GraphicsContext) {
        for i in 0..<2 {
            let s: CGFloat = 2.2 + CGFloat(i) * 0.7
            let origin = CGPoint(x: 17.5 + CGFloat(i) * 2.4, y: 4.0 - CGFloat(i) * 2.2)
            var z = Path()
            z.move(to: origin)
            z.addLine(to: CGPoint(x: origin.x + s, y: origin.y))
            z.addLine(to: CGPoint(x: origin.x, y: origin.y + s))
            z.addLine(to: CGPoint(x: origin.x + s, y: origin.y + s))
            context.stroke(z, with: .color(Color(white: 0.88)),
                           style: StrokeStyle(lineWidth: 0.7, lineCap: .round, lineJoin: .round))
        }
    }

    private func drawFly(into context: inout GraphicsContext) {
        let p = CGPoint(x: 27.5, y: 5.0)
        var wing = Path()
        wing.addEllipse(in: CGRect(x: p.x - 1.6, y: p.y - 0.5, width: 1.3, height: 1.0))
        wing.addEllipse(in: CGRect(x: p.x + 0.3, y: p.y - 0.5, width: 1.3, height: 1.0))
        context.fill(wing, with: .color(Color(white: 0.78)))
        context.fill(Path(ellipseIn: CGRect(x: p.x - 0.55, y: p.y - 0.55, width: 1.1, height: 1.1)),
                     with: .color(Color(white: 0.2)))
    }
}

extension Species {
    struct Palette {
        let body: Color
        let accent: Color
        let ink: Color
    }

    var palette: Palette {
        switch self {
        case .cat:
            return Palette(body: Color(red: 0.93, green: 0.70, blue: 0.52),
                           accent: Color(red: 0.62, green: 0.40, blue: 0.30),
                           ink: Color(red: 0.12, green: 0.10, blue: 0.10))
        case .dog:
            return Palette(body: Color(red: 0.80, green: 0.64, blue: 0.44),
                           accent: Color(red: 0.46, green: 0.32, blue: 0.22),
                           ink: Color(red: 0.12, green: 0.10, blue: 0.10))
        case .capybara:
            return Palette(body: Color(red: 0.70, green: 0.53, blue: 0.38),
                           accent: Color(red: 0.44, green: 0.29, blue: 0.19),
                           ink: Color(red: 0.12, green: 0.10, blue: 0.10))
        case .bear:
            return Palette(body: Color(red: 0.55, green: 0.38, blue: 0.26),
                           accent: Color(red: 0.35, green: 0.23, blue: 0.16),
                           ink: Color(red: 0.10, green: 0.08, blue: 0.08))
        case .monkey:
            return Palette(body: Color(red: 0.52, green: 0.36, blue: 0.26),
                           accent: Color(red: 0.82, green: 0.66, blue: 0.52),
                           ink: Color(red: 0.10, green: 0.08, blue: 0.08))
        case .rat:
            return Palette(body: Color(red: 0.62, green: 0.62, blue: 0.66),
                           accent: Color(red: 0.85, green: 0.70, blue: 0.72),
                           ink: Color(red: 0.12, green: 0.10, blue: 0.12))
        }
    }
}
