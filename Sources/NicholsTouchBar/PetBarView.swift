import SwiftUI
import NicholsKernel
import NicholsPet

/// How much room the bar has.
///
/// The Control Strip is only the rightmost region of the physical bar (~217 pt on
/// a 13" model), not the full width. An item wider than that is attached but
/// clipped, and clipped content receives no touches — which is why the pet
/// appeared on the bar but ignored every tap. See ADR-028.
public enum BarLayout {
    /// Full bar, used when the app owns the Touch Bar (it is frontmost).
    case full
    /// Control Strip region. Pet and one action only; no room for a bubble.
    case compact

    public var width: CGFloat {
        switch self {
        case .full: return 1085
        case .compact: return 217
        }
    }

    public var showsBubble: Bool { self == .full }
    public var actionCount: Int {
        switch self {
        case .full: return 5
        case .compact: return 1
        }
    }
}

public struct PetBarView: View {
    @StateObject private var observer: ModelObserver
    private var model: AppModelProtocol { observer.model }
    let layout: BarLayout
    let width: CGFloat

    public init(model: AppModelProtocol, layout: BarLayout = .full, width: CGFloat? = nil) {
        self._observer = StateObject(wrappedValue: ModelObserver(model: model))
        self.layout = layout
        self.width = width ?? layout.width
    }

    public var body: some View {
        HStack(spacing: 0) {
            // The pet is centred inside its slot. It used to sit left-aligned in a
            // slot narrower than the canvas, which looked cropped.
            petZone
                .frame(width: layout == .compact ? 120 : 200)

            if layout.showsBubble {
                bubbleZone
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            actionZone
        }
        // Fill whatever width the bar gives us. A fixed width became the hosting
        // view's minimum, which made the Touch Bar item report minWidth=1085 and
        // get clipped instead of laid out.
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30)
        .background(Color(red: 0.04, green: 0.04, blue: 0.05))
        .contentShape(Rectangle())
    }

    private var petZone: some View {
        SceneView(
            species: model.species,
            pose: model.pose,
            personality: model.personality,
            scene: model.scene,
            poopCount: model.poopCount,
            reduceMotion: model.reduceMotion,
            mouthCurve: model.mouthCurve
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        // A generous hit area: the whole zone responds, not just painted pixels.
        .contentShape(Rectangle())
        .onTapGesture { model.tapPet() }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: Balance.longPressDuration)
                .onEnded { _ in model.talk() }
        )
        .accessibilityElement()
        .accessibilityLabel(L(LocKey.petAccessibilityLabel, model.petName, model.species.displayName))
        .accessibilityValue(model.mood.rawValue)
        .accessibilityAddTraits(.isButton)
    }

    private var bubbleZone: some View {
        HStack(spacing: 6) {
            if let text = model.bubbleText, !text.isEmpty {
                Text(text)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.96, green: 0.96, blue: 0.97))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .transition(.opacity.combined(with: .offset(y: 3)))
            } else {
                Text(model.petName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.56, green: 0.56, blue: 0.58))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .animation(.easeOut(duration: 0.12), value: model.bubbleText)
    }

    @ViewBuilder
    private var actionZone: some View {
        HStack(spacing: 4) {
            if layout.actionCount >= 5 {
                PetActionButton(icon: "fork.knife", label: L(LocKey.actionFeed), tint: .orange) { model.feed() }
                PetActionButton(icon: "play.fill", label: L(LocKey.actionPlay), tint: .yellow, enabled: model.canPlay) { model.play() }
                PetActionButton(icon: "sparkles", label: L(LocKey.actionClean), tint: .teal) { model.clean() }
                PetActionButton(
                    icon: model.isSleeping ? "sun.max.fill" : "moon.zzz.fill",
                    label: model.isSleeping ? L(LocKey.actionWake) : L(LocKey.actionSleep),
                    tint: .blue
                ) { model.toggleSleep() }
                PetActionButton(icon: "bubble.left.fill", label: L(LocKey.actionTalk), tint: Color(red: 0.35, green: 0.78, blue: 0.98)) {
                    model.talk()
                }
            } else {
                // Compact: a single tap-cycling action, so the strip stays usable
                // without a bubble to explain what each button does.
                PetActionButton(
                    icon: compactActionIcon,
                    label: compactActionLabel,
                    tint: compactActionTint
                ) { performCompactAction() }
            }
        }
        .padding(.trailing, 6)
    }

    /// In compact mode one button cycles through the actions that matter most
    /// right now: clean if dirty, feed if hungry, otherwise a pat.
    private var compactAction: CompactAction {
        if model.poopCount > 0 { return .clean }
        if model.mood == .hungry { return .feed }
        if model.mood == .sleepy { return .sleep }
        return .pat
    }

    private var compactActionIcon: String {
        if model.isSleeping { return "sun.max.fill" }
        switch compactAction {
        case .clean: return "sparkles"
        case .feed: return "fork.knife"
        case .sleep: return "moon.zzz.fill"
        case .pat: return "hand.tap.fill"
        }
    }

    private var compactActionLabel: String {
        if model.isSleeping { return L(LocKey.actionWake) }
        switch compactAction {
        case .clean: return L(LocKey.actionClean)
        case .feed: return L(LocKey.actionFeed)
        case .sleep: return L(LocKey.actionSleep)
        case .pat: return L(LocKey.actionPat)
        }
    }

    private var compactActionTint: Color {
        if model.isSleeping { return .blue }
        switch compactAction {
        case .clean: return .teal
        case .feed: return .orange
        case .sleep: return .blue
        case .pat: return Color(red: 0.98, green: 0.62, blue: 0.75)
        }
    }

    private func performCompactAction() {
        if model.isSleeping {
            model.toggleSleep()
            return
        }
        switch compactAction {
        case .clean: model.clean()
        case .feed: model.feed()
        case .sleep: model.toggleSleep()
        case .pat: model.tapPet()
        }
    }

    enum CompactAction {
        case clean, feed, sleep, pat
    }
}

struct PetActionButton: View {
    let icon: String
    let label: String
    let tint: Color
    var enabled: Bool = true
    let action: () -> Void

    @State private var pressed = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(enabled ? tint : Color(white: 0.4))
            .frame(width: 52, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(pressed ? 0.18 : 0.06))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in pressed = false }
        )
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }
}
