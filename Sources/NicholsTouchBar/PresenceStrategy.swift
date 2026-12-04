import AppKit
import SwiftUI
import NicholsKernel
import NicholsTray

/// The Touch Bar surface the pet lives on.
///
/// Built to match two working open-source implementations (ADR-035):
///
/// - The bar's single item is a **custom `NSView`** with
///   `allowedTouchTypes = [.direct]` and `touchesBegan/Moved/Ended` overrides.
///   That is what delivers taps *with coordinates* and drags. A plain button gives
///   `target/action` but no coordinates; an `NSHostingView` gives neither.
/// - `principalItemIdentifier` is the canvas item, which is also in
///   `defaultItemIdentifiers`.
/// - The bar is presented with the `placement:` variant, and re-presented when the
///   system drops it (sleep, unlock, another app's modal bar).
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

#if NICHOLS_PRIVATE_TOUCHBAR
/// Private-API strategy: a full-width interactive canvas in the system modal
/// region, which stays up regardless of which app is frontmost.
public final class ControlStripPresence: NSObject, TouchBarPresenceStrategy, NSTouchBarDelegate {
    public let kind: PresenceKind = .controlStrip

    public nonisolated static var isSupported: Bool {
        NSClassFromString("NSTouchBar") != nil
    }

    private let trayID = "\(Brand.bundleIdentifier).pet.tray"
    private let canvasID = NSTouchBarItem.Identifier("\(Brand.bundleIdentifier).pet.canvas")

    private var trayButton: NSButton?
    private var bar: NSTouchBar?
    private weak var model: AppModelProtocol?
    private var timers: [Timer] = []
    private var observers: [NSObjectProtocol] = []

    public override init() { super.init() }

    public func activate(model: AppModelProtocol) {
        self.model = model

        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [canvasID]
        // Must be the canvas item, and it must also be in defaultItemIdentifiers.
        bar.principalItemIdentifier = canvasID
        self.bar = bar

        // Control Strip anchor. Doubles as the on/off switch for the pet bar: a
        // filled paw means the bar is showing, an outline paw means it is hidden.
        // A tray button is the one control always reachable beside brightness and
        // sound, so it is the natural place for this.
        let trayItem = NSCustomTouchBarItem(identifier: NSTouchBarItem.Identifier(trayID))
        trayButton = NSButton(title: "🐾", target: self, action: #selector(toggleFromTray))
        if let button = trayButton {
            setTrayIcon(on: true)
            trayItem.view = button
        }
        NBTouchBarTray.installItem(trayItem, identifier: trayID)

        observeSystemEvents()
        showBar()

        // The system drops a modal bar after sleep, unlock, or another app's modal
        // bar (Siri, screenshots, the brightness slider). Re-present on a timer so
        // the pet comes back on its own.
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.rePresentIfNeeded() }
        }
        RunLoop.main.add(timer, forMode: .common)
        timers.append(timer)

        Log.touchbar.info("Control Strip presence activated (modal canvas)")
    }

    /// Filled paw = pet shown, outline paw = hidden. Keeps the Control Strip button
    /// honest about the current state instead of being a one-way "show" button.
    private func setTrayIcon(on: Bool) {
        let name = on ? "pawprint.fill" : "pawprint"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Ultimate Bar")
        image?.isTemplate = true
        trayButton?.image = image
        trayButton?.title = image == nil ? (on ? "🐾" : "○") : ""
        trayButton?.imagePosition = .imageOnly
    }

    /// Tapping the paw toggles the pet bar, so users never have to open the popover.
    @objc private func toggleFromTray() {
        let nowEnabled = !TouchBarPetPreference.enabled
        TouchBarPetPreference.enabled = nowEnabled
        model?.touchBarPetToggledFromTray(enabled: nowEnabled)
        setTrayIcon(on: nowEnabled)
        if nowEnabled {
            showBar()
        } else if let bar {
            NBTouchBarTray.dismiss(bar)
        }
    }

    @objc private func showBar() {
        guard let bar else { return }
        NBTouchBarTray.setCloseBoxVisible(false)
        NBTouchBarTray.present(bar, trayIdentifier: trayID)
    }

    private func rePresentIfNeeded() {
        // Respect the preference: without this the timer re-presented the bar
        // seconds after the tray paw hid it, so the toggle appeared to do nothing.
        guard TouchBarPetPreference.enabled else { return }
        guard let bar, !bar.isVisible else { return }
        showBar()
    }

    private func observeSystemEvents() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.showBar() }
            }
            observers.append(token)
        }
    }

    public func deactivate() {
        timers.forEach { $0.invalidate() }
        timers.removeAll()
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach { center.removeObserver($0) }
        observers.removeAll()
        if let bar { NBTouchBarTray.dismiss(bar) }
        NBTouchBarTray.removeItem(trayID)
        bar = nil
        model = nil
    }

    public func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let model, identifier == canvasID else { return nil }
        return TouchBarFactory.makeCanvasItem(identifier: identifier.rawValue, model: model)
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
    /// True when this build can use the private Control Strip path.
    public static var isPrivatePathUsable: Bool {
        #if NICHOLS_PRIVATE_TOUCHBAR
        return ControlStripPresence.isSupported
        #else
        return false
        #endif
    }

    public static var strategyDescription: String {
        #if NICHOLS_PRIVATE_TOUCHBAR
        return isPrivatePathUsable
            ? "control strip (persistent)"
            : "app-owned (private symbols unavailable)"
        #else
        return "app-owned (App Store build)"
        #endif
    }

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
