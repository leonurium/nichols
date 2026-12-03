import AppKit
import SwiftUI
import NicholsKernel
import NicholsTray

/// How the pet gets onto the Touch Bar. Selected at launch based on hardware
/// and build configuration. Every implementation degrades rather than fails.
@MainActor
public protocol TouchBarPresenceStrategy: AnyObject {
    func activate(model: AppModelProtocol)
    func deactivate()
    var kind: PresenceKind { get }
}

public enum PresenceKind: String, Sendable {
    case controlStrip
    case appOwned
    case disabled
}

/// Public-API strategy: the app owns a Touch Bar while it is the active app.
public final class AppOwnedTouchBar: NSObject, TouchBarPresenceStrategy, NSTouchBarDelegate {
    public let kind: PresenceKind = .appOwned

    private var touchBar: NSTouchBar?
    private weak var model: AppModelProtocol?
    private let identifier = NSTouchBarItem.Identifier("\(Brand.bundleIdentifier).pet")

    public override init() { super.init() }

    public func activate(model: AppModelProtocol) {
        self.model = model
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [identifier]
        bar.customizationIdentifier = NSTouchBar.CustomizationIdentifier("\(Brand.bundleIdentifier).bar")
        touchBar = bar
        NSApplication.shared.touchBar = bar
        Log.touchbar.info("App-owned Touch Bar activated")
    }

    public func deactivate() {
        NSApplication.shared.touchBar = nil
        touchBar = nil
        model = nil
    }

    public func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let model else { return nil }
        return TouchBarFactory.makeItem(identifier: identifier.rawValue, model: model, layout: .full)
    }
}

/// Private-API strategy: the pet stays on the Control Strip regardless of the
/// frontmost app. Compiled out of App Store builds.
#if NICHOLS_PRIVATE_TOUCHBAR
public final class ControlStripPresence: NSObject, TouchBarPresenceStrategy, NSTouchBarDelegate {
    public let kind: PresenceKind = .controlStrip

    private var touchBar: NSTouchBar?
    private weak var model: AppModelProtocol?
    private let identifier = NSTouchBarItem.Identifier("\(Brand.bundleIdentifier).pet.strip")

    public override init() { super.init() }

    /// Reads only thread-safe `dlsym` state (`DFRBridge` holds no AppKit state),
    /// so it is `nonisolated` and callable from non-isolated dependency closures.
    public nonisolated static var isSupported: Bool {
        DFRBridge.shared.controlsStripPresence && DFRBridge.shared.symbolsPresent
    }

    public func activate(model: AppModelProtocol) {
        self.model = model
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [identifier]
        touchBar = bar

        // Registration goes through Objective-C: the identical call from Swift
        // yields an item that paints but never receives touches on macOS 26
        // (ADR-030). The view is still built in Swift/SwiftUI.
        let resolvedWidth = BarLayout.compact.width
        let host = NSHostingView(
            rootView: PetBarView(model: model, layout: .compact, width: resolvedWidth)
        )
        host.frame = NSRect(x: 0, y: 0, width: resolvedWidth, height: 30)
        NBTouchBarTray.attach(
            host,
            identifier: identifier.rawValue,
            width: resolvedWidth,
            height: 30
        ) { [weak self] point in
            MainActor.assumeIsolated {
                self?.model?.barTapped(atX: point.x, width: resolvedWidth)
            }
        }

        // Do NOT also set NSApplication.shared.touchBar here: that registers a
        // second bar which competes with the tray item and stops it receiving
        // input. The tray item alone is enough. See ADR-030.
        Log.touchbar.info("Control Strip presence activated (objc tray shim)")
    }

    public func deactivate() {
        _ = DFRBridge.shared.setControlStripPresence(identifier: identifier.rawValue, visible: false)
        NSApplication.shared.touchBar = nil
        touchBar = nil
        model = nil
    }

    /// Control Strip items must fit the strip region, not the whole bar.
    private func makeItem(model: AppModelProtocol) -> NSTouchBarItem? {
        TouchBarFactory.makeItem(identifier: identifier.rawValue, model: model, layout: .compact)
    }

    public func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let model else { return nil }
        return TouchBarFactory.makeItem(identifier: identifier.rawValue, model: model, layout: .compact)
    }
}
#endif

/// Nothing on screen, used when the machine has no Touch Bar.
public final class DisabledPresence: TouchBarPresenceStrategy {
    public let kind: PresenceKind = .disabled
    public init() {}
    public func activate(model: AppModelProtocol) {}
    public func deactivate() {}
}

public enum PresenceSelector {
    /// True when this build can use the private Control Strip path. Split out
    /// from `make()` so it is queryable and testable without creating a strategy.
    public static var isPrivatePathUsable: Bool {
        #if NICHOLS_PRIVATE_TOUCHBAR
        return ControlStripPresence.isSupported
        #else
        return false
        #endif
    }

    /// Human-readable description of the strategy this build will use. Purely a
    /// function of build flags and `dlsym` state, so it is non-isolated.
    public static var strategyDescription: String {
        #if NICHOLS_PRIVATE_TOUCHBAR
        return isPrivatePathUsable
            ? "control strip (persistent)"
            : "app-owned (private symbols unavailable)"
        #else
        return "app-owned (App Store build)"
        #endif
    }

    /// Order: hardware → private (if compiled in) → public → disabled.
    @MainActor
    public static func make() -> TouchBarPresenceStrategy {
        guard TouchBarDetector.hasTouchBar() else {
            Log.touchbar.notice("No Touch Bar detected; presence disabled")
            return DisabledPresence()
        }
        #if NICHOLS_PRIVATE_TOUCHBAR
        if ControlStripPresence.isSupported {
            return ControlStripPresence()
        }
        Log.touchbar.notice("Private symbols unavailable; falling back to app-owned bar")
        #endif
        return AppOwnedTouchBar()
    }
}
