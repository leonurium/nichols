import AppKit
import Combine
import SwiftUI
import NicholsKernel
import NicholsPet

/// Builds the Touch Bar contents. Composed of three logical zones: pet, bubble,
/// actions. Returns whichever strategy the build is allowed to use.
public enum TouchBarFactory {
    /// The interactive system-modal canvas. This is the item the bar presents.
    @MainActor
    public static func makeCanvasItem(
        identifier: String,
        model: AppModelProtocol
    ) -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: NSTouchBarItem.Identifier(identifier))
        item.visibilityPriority = .high
        let canvas = PetCanvasView(model: model)
        item.view = canvas
        return item
    }

    /// Builds one bar item.
    ///
    /// The width must match the region the item actually occupies. A Control Strip
    /// item is clipped at roughly 217 pt; requesting 1085 pt made AppKit attach it
    /// "too large to fit without clipping", and clipped content receives no
    /// touches. See ADR-028.
    public static func makeItem(
        identifier: String,
        model: AppModelProtocol,
        layout: BarLayout,
        width: CGFloat? = nil
    ) -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: NSTouchBarItem.Identifier(identifier))
        item.visibilityPriority = .high
        let resolvedWidth = width ?? layout.width
        // NSHostingView is what actually renders in the tray region; a plain
        // NSButton with no frame did not appear at all. The host view needs an
        // explicit frame sized to the strip, not the full bar (ADR-028).
        let view = NSHostingView(rootView: PetBarView(model: model, layout: layout, width: resolvedWidth))
        view.frame = NSRect(x: 0, y: 0, width: resolvedWidth, height: 30)
        // The reference control-strip implementation backs its item view with a
        // layer. Without this the view renders but receives no mouse events.
        view.wantsLayer = true
        item.view = view
        return item
    }
}

/// The observable surface the Touch Bar views need. Declared as a protocol so
/// the UI module does not import the app module.
///
/// A Swift existential cannot itself be used with `@ObservedObject` on macOS 13,
/// so the view observes a `ModelObserver` shim that republishes the model's
/// `objectWillChange`.
@MainActor
public protocol AppModelProtocol: AnyObject {
    var objectWillChange: ObservableObjectPublisher { get }
    var petName: String { get }
    var species: Species { get }
    var pose: Pose { get }
    var personality: Personality { get }
    var mood: Mood { get }
    var bubbleText: String? { get }
    var mouthCurve: Double { get }
    var reduceMotion: Bool { get }
    var canPlay: Bool { get }
    var isSleeping: Bool { get }
    var poopCount: Int { get }
    var scene: PlaySession { get }

    /// The interactive canvas reports real touch coordinates, so interactions are
    /// positional: tap the pet, tap empty space to drop food, drag, tap poop.
    func canvasTapped(atFraction x: Double)
    func canvasDragged(toFraction x: Double, velocity: Double)
    /// A press held on the pet: toggles sleep.
    func canvasLongPressed(atFraction x: Double)
    func canvasTouchEnded(atFraction x: Double)
    func canvasTouchCancelled()

    /// The Control Strip paw was tapped, so the popover's toggle must update.
    func touchBarPetToggledFromTray(enabled: Bool)

    /// A named action from the bar's buttons: "pet", "feed", "play", "clean",
    /// "sleep", "talk", "dropfood", "eatpoop".
    func barActionTapped(_ action: String)
    /// A tap on the bar, in view coordinates. Routed to the pet or the action
    /// button depending on where it landed.
    func barTapped(atX x: CGFloat, width: CGFloat)
    func tapPet()
    func feed()
    func play()
    func clean()
    func toggleSleep()
    func talk()
}
