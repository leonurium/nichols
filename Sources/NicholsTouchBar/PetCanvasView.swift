import AppKit
import SwiftUI
import NicholsKernel
import NicholsPet

/// The interactive Touch Bar canvas.
///
/// This is the key piece: a custom `NSView` with `allowedTouchTypes = [.direct]`
/// that overrides `touchesBegan/Moved/Ended`. That is what delivers Touch Bar
/// taps **with coordinates** and drags. A plain `NSButton` gives `target/action`
/// but no position; an `NSHostingView` gives neither (ADR-035).
@MainActor
public final class PetCanvasView: NSView {
    public static let size = NSSize(width: 1085, height: 30)

    private weak var model: AppModelProtocol?
    private var hosting: NSHostingView<CanvasSceneView>?
    private var touchIdentity: (any NSCopying & NSObjectProtocol)?
    private var lastTouchX: CGFloat = 0
    private var lastTouchTime: TimeInterval = 0
    /// Detects a long press on the pet, which toggles sleep.
    private var pressStart: TimeInterval = 0
    private var pressStartX: CGFloat = 0
    private var longPressFired = false

    private var skyTimer: Timer?

    public init(model: AppModelProtocol) {
        self.model = model
        super.init(frame: NSRect(origin: .zero, size: Self.size))

        // Direct touches are the whole point: mouse events are not delivered here.
        allowedTouchTypes = [.direct]
        wantsRestingTouches = false

        let host = NSHostingView(rootView: CanvasSceneView(model: model))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        hosting = host

        // The sky follows the clock, so refresh it occasionally. Five minutes is
        // far finer than the palette actually changes and costs nothing.
        let timer = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshSky() }
        }
        RunLoop.main.add(timer, forMode: .common)
        skyTimer = timer
    }

    deinit { skyTimer?.invalidate() }

    private func refreshSky() {
        guard let model else { return }
        hosting?.rootView = CanvasSceneView(model: model)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override var intrinsicContentSize: NSSize { Self.size }
    public override var isOpaque: Bool { true }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Fraction of the width, 0...1.
    private func fraction(_ x: CGFloat) -> Double {
        guard bounds.width > 0 else { return 0.5 }
        return Double(max(0, min(1, x / bounds.width)))
    }

    public override func touchesBegan(with event: NSEvent) {
        guard let touch = event.touches(matching: .began, in: self).first else { return }
        touchIdentity = touch.identity
        lastTouchX = touch.location(in: self).x
        lastTouchTime = ProcessInfo.processInfo.systemUptime
        pressStart = lastTouchTime
        pressStartX = lastTouchX
        longPressFired = false
        model?.canvasTapped(atFraction: fraction(lastTouchX))
    }

    public override func touchesMoved(with event: NSEvent) {
        guard let id = touchIdentity else { return }

        // Held still on the pet for long enough: treat it as a sleep/wake request.
        if !longPressFired,
           ProcessInfo.processInfo.systemUptime - pressStart > 0.6,
           abs(lastTouchX - pressStartX) < 8 {
            longPressFired = true
            model?.canvasLongPressed(atFraction: fraction(pressStartX))
        }
        for touch in event.touches(matching: .moved, in: self) where touch.identity.isEqual(id) {
            let x = touch.location(in: self).x
            let now = ProcessInfo.processInfo.systemUptime
            let velocity = Double((x - lastTouchX) / CGFloat(max(0.016, now - lastTouchTime)))
            lastTouchX = x
            lastTouchTime = now
            model?.canvasDragged(toFraction: fraction(x), velocity: velocity)
            break
        }
    }

    public override func touchesEnded(with event: NSEvent) {
        // A press that ended without moving and lasted past the threshold also
        // counts: Touch Bar `touchesMoved` is not guaranteed while holding still.
        if !longPressFired,
           ProcessInfo.processInfo.systemUptime - pressStart > 0.6,
           abs(lastTouchX - pressStartX) < 8 {
            longPressFired = true
            model?.canvasLongPressed(atFraction: fraction(pressStartX))
        }
        guard let id = touchIdentity else { return }
        for touch in event.touches(matching: .ended, in: self) where touch.identity.isEqual(id) {
            model?.canvasTouchEnded(atFraction: fraction(touch.location(in: self).x))
            break
        }
        touchIdentity = nil
    }

    public override func touchesCancelled(with event: NSEvent) {
        model?.canvasTouchCancelled()
        touchIdentity = nil
    }
}
