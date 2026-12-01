import AppKit
import ComposableArchitecture
import Foundation
import NicholsKernel

/// Injected Touch Bar presence and hardware detection.
///
/// This is the dependency that makes ADR-014's headline claim real: whether the
/// pet persists on the Control Strip, and which strategy was chosen, becomes an
/// assertion instead of something you can only check by looking at the hardware.
@DependencyClient
public struct TouchBarClient: Sendable {
    /// True when this Mac has a Touch Bar at all.
    public var isAvailable: @Sendable () -> Bool = { false }

    /// Which presence strategy was selected at launch, and why.
    public var describeStrategy: @Sendable () -> String = { "disabled" }

    /// True when the private Control Strip path is compiled in and usable.
    public var supportsPersistentPresence: @Sendable () -> Bool = { false }
}

public extension DependencyValues {
    var touchBar: TouchBarClient {
        get { self[TouchBarClient.self] }
        set { self[TouchBarClient.self] = newValue }
    }
}

extension TouchBarClient: DependencyKey {
    public static var liveValue: TouchBarClient {
        TouchBarClient(
            isAvailable: { TouchBarDetector.hasTouchBar() },
            describeStrategy: { PresenceSelector.strategyDescription },
            supportsPersistentPresence: { PresenceSelector.isPrivatePathUsable }
        )
    }

    /// Deterministic values for tests and previews.
    public static func test(
        isAvailable: Bool = true,
        persistent: Bool = false,
        strategy: String = "test"
    ) -> TouchBarClient {
        TouchBarClient(
            isAvailable: { isAvailable },
            describeStrategy: { strategy },
            supportsPersistentPresence: { persistent }
        )
    }
}
