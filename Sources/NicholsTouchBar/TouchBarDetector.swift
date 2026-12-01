import AppKit
import NicholsKernel

/// Hardware probe.
///
/// Two facts make this subtler than it looks, both verified on hardware:
///
/// 1. `DFRGetStatus()` is a **bitmask, not a boolean**. Observed values include `1`
///    and `5` (`0b101`). Comparing `== 1` produced false negatives.
/// 2. The status reads **0 whenever the Touch Bar display is powered down** — for
///    example when the Mac display sleeps or dims. A one-shot read at launch can
///    therefore say "no Touch Bar" on hardware that plainly has one, and refusing
///    to start on that basis made the app unlaunchable.
///
/// So the probe is: present if any read reports the presence bit, and the model
/// identifier is treated as corroboration rather than a requirement.
public enum TouchBarDetector {
    /// Presence bit in the `DFRGetStatus()` bitmask.
    static let presentBit: Int32 = 0b1

    /// Model identifiers of Macs that shipped with a Touch Bar. Used only when the
    /// DFR stack is not reporting a status at all.
    static let touchBarModels: Set<String> = [
        "MacBookPro13,1", "MacBookPro13,2", "MacBookPro13,3",
        "MacBookPro14,1", "MacBookPro14,2", "MacBookPro14,3",
        "MacBookPro15,1", "MacBookPro15,2", "MacBookPro15,3", "MacBookPro15,4",
        "MacBookPro16,1", "MacBookPro16,2", "MacBookPro16,3", "MacBookPro16,4",
        "MacBookPro17,1"
    ]

    public static func hasTouchBar() -> Bool {
        // Ensure AppKit has initialized its class table before class lookup.
        _ = NSApplication.shared

        if let status = DFRBridge.shared.status(), (status & presentBit) != 0 {
            return true
        }
        // Status 0 with the symbols available means "display is off", not "no
        // hardware". Fall back to the model identifier so a sleeping display can
        // never stop the app from starting.
        if DFRBridge.shared.symbolsPresent {
            return isKnownTouchBarModel
        }
        return false
    }

    /// The hardware model identifier, e.g. `MacBookPro17,1`.
    static var modelIdentifier: String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }

    static var isKnownTouchBarModel: Bool {
        touchBarModels.contains(modelIdentifier)
    }
}

/// The only place private DFR symbols are touched. All resolution is dynamic;
/// absence is reported, never fatal, so the app can degrade.
final class DFRBridge {
    static let shared = DFRBridge()

    private typealias GetStatus = @convention(c) () -> Int32
    private typealias SetStatus = @convention(c) (Int32) -> Void
    private typealias SetPresence = @convention(c) (NSString, Bool) -> Void

    private let handle: UnsafeMutableRawPointer?
    private let getStatus: GetStatus?
    private let setStatus: SetStatus?
    private let setPresence: SetPresence?

    var symbolsPresent: Bool {
        getStatus != nil
    }

    var controlsStripPresence: Bool {
        setPresence != nil
    }

    private init() {
        let path = "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation"
        let handle = dlopen(path, RTLD_NOW)
        self.handle = handle

        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            guard let handle, let ptr = dlsym(handle, name) else { return nil }
            return unsafeBitCast(ptr, to: type)
        }

        getStatus = symbol("DFRGetStatus", as: GetStatus.self)
        setStatus = symbol("DFRSetStatus", as: SetStatus.self)
        setPresence = symbol("DFRElementSetControlStripPresenceForIdentifier", as: SetPresence.self)
    }

    func status() -> Int32? {
        getStatus?()
    }

    /// Registers a control-strip item so it persists while other apps are frontmost.
    func setControlStripPresence(identifier: String, visible: Bool) -> Bool {
        guard let setPresence else { return false }
        setPresence(identifier as NSString, visible)
        return true
    }

    /// Presents a bar in the system modal region (the Touch Bar while another app
    /// is frontmost). Without this, a tray item is *attached* — so it paints — but
    /// it is never presented, and presented is what makes it interactive.
    ///
    /// Discovered by enumerating `NSTouchBar`'s method list on macOS 26: the older
    /// `presentSystemModalFunctionBar:` used by sample code is gone.
    @MainActor
    func presentSystemModal(_ bar: NSTouchBar, identifier: String) -> Bool {
        // macOS 26 renamed this: the documented `presentSystemModalFunctionBar:`
        // no longer exists, `presentSystemModalTouchBar:systemTrayItemIdentifier:`
        // does. Verified by enumerating the class's method list at runtime.
        let selector = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        guard let cls = NSClassFromString("NSTouchBar") as AnyObject?,
              let meta = object_getClass(cls),
              class_respondsToSelector(meta, selector)
        else {
            Log.touchbar.error("presentSystemModalFunctionBar unavailable")
            return false
        }
        typealias Fn = @convention(c) (AnyObject, Selector, NSTouchBar, NSString) -> Void
        let fn = unsafeBitCast(class_getMethodImplementation(meta, selector), to: Fn.self)
        fn(cls, selector, bar, identifier as NSString)
        return true
    }

    /// Shows a close box while the modal bar is frontmost.
    func systemModalShowsCloseBox(_ shows: Bool) {
        typealias Fn = @convention(c) (Bool) -> Void
        guard let ptr = dlsym(handle, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(ptr, to: Fn.self)(shows)
    }

    /// The class-method entry point Apple still ships but does not document.
    /// Verified present on macOS 26 as `+[NSTouchBarItem addSystemTrayItem:]`.
    @MainActor
    func addSystemTrayItem(_ item: NSTouchBarItem) -> Bool {
        let selector = NSSelectorFromString("addSystemTrayItem:")
        guard let cls = NSClassFromString("NSTouchBarItem") as AnyObject?,
              let meta = object_getClass(cls),
              class_respondsToSelector(meta, selector)
        else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector, NSTouchBarItem) -> Void
        let fn = unsafeBitCast(class_getMethodImplementation(meta, selector), to: Fn.self)
        fn(cls, selector, item)
        return true
    }
}
