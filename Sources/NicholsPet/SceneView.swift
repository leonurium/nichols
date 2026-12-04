import SwiftUI
import NicholsKernel

/// The on-bar scene: the pet at its current position, any dropped food, and any
/// poop waiting to be cleaned.
///
/// The Touch Bar reports no tap coordinates (ADR-033), so nothing here is
/// position-sensitive. It is drawn to communicate state; the buttons drive it.
public struct SceneView: View {
    public let species: Species
    public let pose: Pose
    public let personality: Personality
    public let scene: PlaySession
    public let poopCount: Int
    public let reduceMotion: Bool
    public let mouthCurve: Double
    /// Time-of-day palette for the hills. Passed in so the view stays pure; the
    /// caller derives it from the clock.
    public let sky: SkyPalette

    public init(
        species: Species,
        pose: Pose,
        personality: Personality,
        scene: PlaySession,
        poopCount: Int,
        reduceMotion: Bool,
        mouthCurve: Double,
        sky: SkyPalette = SkyPalette.at(hour: 12)
    ) {
        self.species = species
        self.pose = pose
        self.personality = personality
        self.scene = scene
        self.poopCount = poopCount
        self.reduceMotion = reduceMotion
        self.mouthCurve = mouthCurve
        self.sky = sky
    }

    public var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack(alignment: .leading) {
                HillsBackground(palette: sky)
                // Facing direction follows the walk target, so the pet turns
                // around instead of sliding backwards.
                pet
                    .frame(width: min(h * 1.2, 40), height: h)
                    .offset(x: petOffset(width: w))

                if isSleepingPose {
                    SleepMarks(reduceMotion: reduceMotion)
                        .offset(x: petOffset(width: w) + min(h * 1.2, 40) - h * 0.15,
                                y: -h * 0.18)
                }

                if scene.activity == .idle || isSleepingPose {
                    EmptyView()
                }

                ForEach(scene.food) { item in
                    FoodGlyph(variant: abs(item.id.hashValue) % 4 + scene.food.count)
                        .frame(width: h * 0.45, height: h * 0.45)
                        .offset(x: CGFloat(item.x) * w - h * 0.225, y: 0)
                }

                ForEach(Array(PlaySession.poopPositions(count: poopCount).enumerated()),
                        id: \.offset) { pair in
                    PoopGlyph()
                        .frame(width: h * 0.55, height: h * 0.55)
                        // Sits on the grass, above the ground strip, so it is not
                        // lost against the brown treeline.
                        .offset(x: CGFloat(pair.element) * w - h * 0.275,
                                y: h * 0.10)
                }
            }
            .frame(width: w, height: h, alignment: .leading)
        }
    }

    /// True when the pet is drawn asleep, so the Zzz overlay appears.
    private var isSleepingPose: Bool { pose == .sleeping }

    /// Pet x in points, kept inside the bar and flipped when walking left.
    private func petOffset(width: CGFloat) -> CGFloat {
        let petWidth = min(40, width)
        let span = max(width - petWidth - 4, 1)
        let x = CGFloat(scene.petX) * span
        return x
    }

    private var isFacingLeft: Bool {
        guard let target = scene.targetX else { return false }
        return target < scene.petX
    }

    @ViewBuilder
    private var pet: some View {
        let base = AnimatedPet(
            species: species,
            pose: pose,
            personality: personality,
            reduceMotion: reduceMotion,
            mouthCurveOverride: mouthCurve,
            reactionCells: CGFloat(scene.reactionHop),
            isTravelling: scene.targetX != nil
        )
        if isFacingLeft {
            base.scaleEffect(x: -1, y: 1)
        } else {
            base
        }
    }
}

/// Pixel food. A drumstick alone got repetitive, so the glyph cycles through a
/// few recognisable snacks: drumstick, burger, pizza slice, fried egg.
struct FoodGlyph: View {
    /// Stable per food item so a pellet does not change shape mid-walk.
    let variant: Int

    private static let meat = Color(red: 0.72, green: 0.36, blue: 0.22)
    private static let meatLight = Color(red: 0.86, green: 0.52, blue: 0.34)
    private static let bone = Color(red: 0.95, green: 0.93, blue: 0.86)
    private static let bun = Color(red: 0.82, green: 0.60, blue: 0.34)
    private static let cheese = Color(red: 0.96, green: 0.78, blue: 0.30)
    private static let crust = Color(red: 0.78, green: 0.52, blue: 0.28)
    private static let yolk = Color(red: 0.98, green: 0.74, blue: 0.16)
    private static let white = Color(red: 0.97, green: 0.96, blue: 0.94)
    private static let lettuce = Color(red: 0.45, green: 0.72, blue: 0.36)

    var body: some View {
        Canvas { ctx, size in
            let cols: CGFloat = 8, rows: CGFloat = 7
            let cw = size.width / cols
            let ch = size.height / rows
            func cell(_ x: Int, _ y: Int, _ color: Color) {
                ctx.fill(Path(CGRect(x: CGFloat(x)*cw, y: CGFloat(y)*ch,
                                     width: cw, height: ch)),
                         with: .color(color))
            }
            switch variant % 4 {
            case 0: drawDrumstick(cell)
            case 1: drawBurger(cell)
            case 2: drawPizza(cell)
            default: drawEgg(cell)
            }
        }
    }

    private func drawDrumstick(_ cell: (Int, Int, Color) -> Void) {
        cell(1,2,FoodGlyph.meat); cell(2,2,FoodGlyph.meat); cell(3,2,FoodGlyph.meat)
        cell(1,3,FoodGlyph.meat); cell(2,3,FoodGlyph.meatLight); cell(3,3,FoodGlyph.meat); cell(4,3,FoodGlyph.meat)
        cell(1,4,FoodGlyph.meat); cell(2,4,FoodGlyph.meat); cell(3,4,FoodGlyph.meat); cell(4,4,FoodGlyph.meat)
        cell(2,5,FoodGlyph.meat); cell(3,5,FoodGlyph.meat)
        cell(5,4,FoodGlyph.bone); cell(6,3,FoodGlyph.bone); cell(6,2,FoodGlyph.bone)
    }

    private func drawBurger(_ cell: (Int, Int, Color) -> Void) {
        cell(1,1,FoodGlyph.bun); cell(2,1,FoodGlyph.bun); cell(3,1,FoodGlyph.bun)
        cell(4,1,FoodGlyph.bun); cell(5,1,FoodGlyph.bun)
        cell(1,2,FoodGlyph.lettuce); cell(2,2,FoodGlyph.lettuce)
        cell(3,2,FoodGlyph.lettuce); cell(4,2,FoodGlyph.lettuce); cell(5,2,FoodGlyph.lettuce)
        cell(1,3,FoodGlyph.meat); cell(2,3,FoodGlyph.meat)
        cell(3,3,FoodGlyph.meat); cell(4,3,FoodGlyph.meat); cell(5,3,FoodGlyph.meat)
        cell(1,4,FoodGlyph.cheese); cell(2,4,FoodGlyph.cheese)
        cell(3,4,FoodGlyph.cheese); cell(4,4,FoodGlyph.cheese); cell(5,4,FoodGlyph.cheese)
        cell(1,5,FoodGlyph.bun); cell(2,5,FoodGlyph.bun); cell(3,5,FoodGlyph.bun)
        cell(4,5,FoodGlyph.bun); cell(5,5,FoodGlyph.bun)
    }

    private func drawPizza(_ cell: (Int, Int, Color) -> Void) {
        // A wedge: crust at the bottom, point at the top.
        cell(3,1,FoodGlyph.crust)
        cell(2,2,FoodGlyph.cheese); cell(3,2,FoodGlyph.cheese); cell(4,2,FoodGlyph.cheese)
        cell(2,3,FoodGlyph.cheese); cell(3,3,FoodGlyph.meat); cell(4,3,FoodGlyph.cheese)
        cell(1,4,FoodGlyph.cheese); cell(2,4,FoodGlyph.cheese)
        cell(3,4,FoodGlyph.cheese); cell(4,4,FoodGlyph.cheese); cell(5,4,FoodGlyph.cheese)
        cell(1,5,FoodGlyph.crust); cell(2,5,FoodGlyph.crust); cell(3,5,FoodGlyph.crust)
        cell(4,5,FoodGlyph.crust); cell(5,5,FoodGlyph.crust)
    }

    private func drawEgg(_ cell: (Int, Int, Color) -> Void) {
        cell(2,2,FoodGlyph.white); cell(3,2,FoodGlyph.white); cell(4,2,FoodGlyph.white)
        cell(1,3,FoodGlyph.white); cell(2,3,FoodGlyph.white); cell(3,3,FoodGlyph.yolk)
        cell(4,3,FoodGlyph.white); cell(5,3,FoodGlyph.white)
        cell(1,4,FoodGlyph.white); cell(2,4,FoodGlyph.white); cell(3,4,FoodGlyph.yolk)
        cell(4,4,FoodGlyph.white); cell(5,4,FoodGlyph.white)
        cell(2,5,FoodGlyph.white); cell(3,5,FoodGlyph.white); cell(4,5,FoodGlyph.white)
    }
}

/// A small pixel poop, so it reads as something to clean rather than a blob.
struct PoopGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let c = size.width / 5
            // Three stacked tiers with a tapered top read as a poop silhouette.
            // Drawn in a warm dark brown with a lighter cap so it stays legible on
            // both grass and trees — it was previously invisible against them.
            let body = Color(red: 0.36, green: 0.22, blue: 0.12)
            let shade = Color(red: 0.24, green: 0.14, blue: 0.07)
            let cap = Color(red: 0.55, green: 0.36, blue: 0.20)
            let cells: [(Int, Int, Color)] = [
                (2,0,cap),
                (1,1,cap),(2,1,cap),(3,1,cap),
                (1,2,body),(2,2,body),(3,2,body),(4,2,body),
                (0,3,shade),(1,3,body),(2,3,body),(3,3,body),(4,3,body),(5,3,shade)
            ]
            for (x, y, color) in cells {
                ctx.fill(Path(CGRect(x: CGFloat(x)*c, y: CGFloat(y)*c, width: c, height: c)),
                         with: .color(color))
            }
        }
    }
}
