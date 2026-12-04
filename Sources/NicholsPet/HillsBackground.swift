import SwiftUI
import NicholsKernel

/// A hillside at 30 pt tall: sky gradient, two hill ridges, ground, and a few
/// trees. Colours come from `SkyPalette`, so it is dark at night and light from
/// morning to afternoon.
///
/// Everything is drawn in whole points and aligned to the pixel grid so the scene
/// keeps the same hard-edged look as the pet sprites.
public struct HillsBackground: View {
    public let palette: SkyPalette

    public init(palette: SkyPalette) {
        self.palette = palette
    }

    public var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            guard w > 0, h > 0 else { return }

            // Sky.
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(
                        Gradient(colors: [color(palette.skyTop), color(palette.skyBottom)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: h * 0.75)
                     ))

            // Stars, only at night.
            if palette.isNight {
                var i = 0
                while i < 26 {
                    let x = CGFloat((i * 47 + 13) % 100) / 100 * w
                    let y = CGFloat((i * 29 + 7) % 45) / 100 * h
                    let s: CGFloat = (i % 3 == 0) ? 1.5 : 1
                    ctx.fill(Path(CGRect(x: x, y: y, width: s, height: s)),
                             with: .color(.white.opacity(i % 4 == 0 ? 0.85 : 0.45)))
                    i += 1
                }
            }

            // Far ridge: two overlapping humps so it reads as a hill range rather
            // than a flat band of colour.
            var far = Path()
            far.move(to: CGPoint(x: 0, y: h * 0.70))
            far.addQuadCurve(to: CGPoint(x: w * 0.52, y: h * 0.66),
                             control: CGPoint(x: w * 0.26, y: h * 0.22))
            far.addQuadCurve(to: CGPoint(x: w, y: h * 0.62),
                             control: CGPoint(x: w * 0.80, y: h * 0.34))
            far.addLine(to: CGPoint(x: w, y: h))
            far.addLine(to: CGPoint(x: 0, y: h))
            far.closeSubpath()
            ctx.fill(far, with: .color(color(palette.hillFar)))

            // Near ridge, steeper and lower, offset from the far one so the two
            // silhouettes do not line up.
            var near = Path()
            near.move(to: CGPoint(x: 0, y: h * 0.84))
            near.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.74),
                              control: CGPoint(x: w * 0.24, y: h * 0.48))
            near.addQuadCurve(to: CGPoint(x: w, y: h * 0.80),
                              control: CGPoint(x: w * 0.82, y: h * 0.58))
            near.addLine(to: CGPoint(x: w, y: h))
            near.addLine(to: CGPoint(x: 0, y: h))
            near.closeSubpath()
            ctx.fill(near, with: .color(color(palette.hillNear)))

            // Ground strip the pet stands on.
            let groundH = max(h * 0.18, 4)
            ctx.fill(Path(CGRect(x: 0, y: h - groundH, width: w, height: groundH)),
                     with: .color(color(palette.ground)))

            // Low bushes along the ground, so the treeline has something at its foot.
            let bushH = h * 0.16
            for fx in [0.09, 0.20, 0.28, 0.72, 0.83, 0.91] {
                let x = CGFloat(fx) * w
                let rect = CGRect(x: x - bushH, y: h - bushH * 1.1,
                                  width: bushH * 2, height: bushH)
                ctx.fill(Path(roundedRect: rect, cornerRadius: bushH * 0.5),
                         with: .color(color(palette.foliage.mixed(
                            with: SkyPalette.RGB(0, 0, 0), amount: 0.15))))
            }

            // A few trees on the near ridge, spaced so they never crowd the pet.
            let treeH = h * 0.52
            for (index, fx) in [0.05, 0.11, 0.17, 0.24, 0.79, 0.86, 0.93, 0.98].enumerated() {
                let x = CGFloat(fx) * w
                drawTree(into: &ctx, at: CGPoint(x: x, y: h * 0.82), height: treeH,
                         wide: index % 2 == 0)
            }
        }
    }

    private func drawTree(into ctx: inout GraphicsContext, at base: CGPoint, height: CGFloat, wide: Bool) {
        let trunkW = max(1.5, height * 0.10)
        let trunkTop = base.y - height * 0.45
        ctx.fill(Path(CGRect(x: base.x - trunkW / 2, y: trunkTop,
                             width: trunkW, height: height * 0.45)),
                 with: .color(color(palette.ground.mixed(with: SkyPalette.RGB(0, 0, 0),
                                                         amount: 0.45))))

        // Two stacked triangles give a conifer silhouette; `wide` varies the shape
        // so the row reads as a small forest rather than a repeated stamp.
        let crownW = wide ? height * 1.15 : height * 0.92
        let layers: [(CGFloat, CGFloat)] = [(0.42, 0.55), (0.52, 0.75)]
        for (top, bottom) in layers {
            var crown = Path()
            crown.move(to: CGPoint(x: base.x, y: base.y - height * top))
            crown.addLine(to: CGPoint(x: base.x - crownW / 2, y: base.y - height * (bottom - 0.30)))
            crown.addLine(to: CGPoint(x: base.x + crownW / 2, y: base.y - height * (bottom - 0.30)))
            crown.closeSubpath()
            ctx.fill(crown, with: .color(color(palette.foliage)))
        }
    }

    private func color(_ rgb: SkyPalette.RGB) -> Color {
        Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }
}
