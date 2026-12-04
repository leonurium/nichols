import SwiftUI
import NicholsKernel
import NicholsPet

/// What the Touch Bar canvas shows: the pet, food, and poop across the full width.
///
/// Deliberately *not* `PetBarView`: that view draws an action-button row, which is
/// redundant now that the canvas handles taps and drags directly, and it confines
/// the scene to a fixed left-hand zone so the poop glyphs end up somewhere the hit
/// test does not expect.
public struct CanvasSceneView: View {
    @StateObject private var observer: ModelObserver
    private var model: AppModelProtocol { observer.model }

    public init(model: AppModelProtocol) {
        self._observer = StateObject(wrappedValue: ModelObserver(model: model))
    }

    /// Local hour as a fractional value, used to pick the sky palette.
    static func currentHour(now: Date = Date(), calendar: Calendar = .current) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let hour = Double(parts.hour ?? 12)
        let minute = Double(parts.minute ?? 0)
        return hour + minute / 60.0
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            Color(red: 0.04, green: 0.04, blue: 0.05)

            SceneView(
                species: model.species,
                pose: model.pose,
                personality: model.personality,
                scene: model.scene,
                poopCount: model.poopCount,
                reduceMotion: model.reduceMotion,
                mouthCurve: model.mouthCurve,
                sky: SkyPalette.at(hour: Self.currentHour())
            )

            if let text = model.bubbleText, !text.isEmpty {
                Text(text)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.96, green: 0.96, blue: 0.97))
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.black.opacity(0.45))
                    )
                    .frame(maxWidth: .infinity, alignment: .center)
                    .transition(.opacity)
            }
        }
    }
}
