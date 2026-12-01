import ComposableArchitecture
import Foundation
import NicholsKernel
import ServiceManagement

/// Launch at login, behind a dependency so it can be tested without touching the
/// real login-item database (PRD F6.2).
@DependencyClient
public struct LoginItemClient: Sendable {
    /// Whether the app is currently registered to launch at login.
    public var isEnabled: @Sendable () -> Bool = { false }

    /// Registers or unregisters the main app as a login item.
    /// Returns nil on success, or a user-presentable reason on failure.
    public var setEnabled: @Sendable (Bool) -> String? = { _ in "not supported" }
}

public extension DependencyValues {
    var loginItem: LoginItemClient {
        get { self[LoginItemClient.self] }
        set { self[LoginItemClient.self] = newValue }
    }
}

extension LoginItemClient: DependencyKey {
    public static var liveValue: LoginItemClient {
        LoginItemClient(
            isEnabled: {
                guard #available(macOS 13.0, *) else { return false }
                return SMAppService.mainApp.status == .enabled
            },
            setEnabled: { enabled in
                guard #available(macOS 13.0, *) else {
                    return "Launch at login needs macOS 13 or later."
                }
                let service = SMAppService.mainApp
                do {
                    if enabled {
                        // Registering twice is harmless; guard anyway so the
                        // status check stays honest.
                        if service.status != .enabled {
                            try service.register()
                        }
                    } else if service.status == .enabled {
                        try service.unregister()
                    }
                    return nil
                } catch {
                    // Most commonly the user denied the background-item prompt,
                    // or macOS is holding it in requiresApproval.
                    return error.localizedDescription
                }
            }
        )
    }

    /// Deterministic stub for tests and previews.
    public static func test(enabled: Bool = false, failure: String? = nil) -> LoginItemClient {
        let state = LockedFlag(enabled)
        return LoginItemClient(
            isEnabled: { state.value },
            setEnabled: { desired in
                if let failure { return failure }
                state.value = desired
                return nil
            }
        )
    }
}

/// Small thread-safe box so the test stub can model state.
final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Bool

    init(_ value: Bool) { self.stored = value }

    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}
