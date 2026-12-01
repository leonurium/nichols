import Foundation
import NicholsKernel

/// The three ways the pet can think. One enum, three clear choices — this is the
/// whole of the "seamless" UX the user asked for (ADR-021).
public enum AIMode: String, Sendable, CaseIterable, Identifiable {
    /// Apple Intelligence. Free, offline, no account. Apple silicon + macOS 26 only.
    case onDevice
    /// Ultimate Bar's own cloud. Free tier, no account, no key.
    case cloud
    /// The user's own API key and provider.
    case ownKey

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .onDevice: return LocKey.modeOnDevice
        case .cloud: return LocKey.modeCloud
        case .ownKey: return LocKey.modeOwnKey
        }
    }

    public var subtitleKey: String {
        switch self {
        case .onDevice: return LocKey.modeOnDeviceSubtitle
        case .cloud: return LocKey.modeCloudSubtitle
        case .ownKey: return LocKey.modeOwnKeySubtitle
        }
    }

    public var systemImage: String {
        switch self {
        case .onDevice: return "cpu"
        case .cloud: return "cloud.fill"
        case .ownKey: return "key.fill"
        }
    }
}

public extension AIPreferences {
    /// Mode is derived from the stored preferences so existing installs migrate
    /// without a schema change: on-device preference, else cloud if enabled, else
    /// own key.
    var mode: AIMode {
        if useCloud { return .cloud }
        if preferOnDevice { return .onDevice }
        return .ownKey
    }

    mutating func setMode(_ mode: AIMode) {
        switch mode {
        case .onDevice:
            preferOnDevice = true
            useCloud = false
        case .cloud:
            useCloud = true
            preferOnDevice = false
        case .ownKey:
            useCloud = false
            preferOnDevice = false
        }
    }
}

/// Resolves the mode into a concrete brain, with explicit reasons when a mode is
/// unavailable so the UI can explain instead of failing silently.
public struct ModeResolver {
    public struct Outcome: Sendable {
        public let brain: PetBrain
        public let requested: AIMode
        /// Set when the requested mode could not be used and a fallback was chosen.
        public let fallbackReason: String?

        public init(brain: PetBrain, requested: AIMode, fallbackReason: String? = nil) {
            self.brain = brain
            self.requested = requested
            self.fallbackReason = fallbackReason
        }

        public var didFallBack: Bool { fallbackReason != nil }
    }

    public static func resolve(
        preferences: AIPreferences,
        cloudBaseURL: URL?,
        deviceID: String,
        session: URLSession = .shared
    ) async -> Outcome {
        let requested = preferences.mode

        switch requested {
        case .onDevice:
            let brain = AppleOnDeviceBrain()
            if await brain.availability().isAvailable {
                return Outcome(brain: brain, requested: requested)
            }
            let reason = await brain.availability()
            if case .unavailable(let detail) = reason {
                // Fall through to cloud, which needs nothing from the user.
                if let cloud = await cloudOutcome(
                    preferences: preferences, baseURL: cloudBaseURL,
                    deviceID: deviceID, session: session
                ) {
                    return Outcome(brain: cloud, requested: requested, fallbackReason: detail)
                }
                return Outcome(
                    brain: ScriptedBrain(language: preferences.language),
                    requested: requested,
                    fallbackReason: detail
                )
            }
            return Outcome(brain: brain, requested: requested)

        case .cloud:
            if let cloud = await cloudOutcome(
                preferences: preferences, baseURL: cloudBaseURL,
                deviceID: deviceID, session: session
            ) {
                return Outcome(brain: cloud, requested: requested)
            }
            return Outcome(
                brain: ScriptedBrain(language: preferences.language),
                requested: requested,
                fallbackReason: "The cloud service is not configured."
            )

        case .ownKey:
            let brain = BrainResolver.resolveOwnKey(preferences: preferences, session: session)
            if await brain.availability().isAvailable {
                return Outcome(brain: brain, requested: requested)
            }
            return Outcome(
                brain: ScriptedBrain(language: preferences.language),
                requested: requested,
                fallbackReason: "No API key set."
            )
        }
    }

    private static func cloudOutcome(
        preferences: AIPreferences,
        baseURL: URL?,
        deviceID: String,
        session: URLSession
    ) async -> PetBrain? {
        guard let baseURL, !deviceID.isEmpty else { return nil }
        return CloudBrain(
            config: CloudBrain.Config(baseURL: baseURL, language: preferences.language),
            deviceID: deviceID,
            session: session
        )
    }
}

public extension BrainResolver {
    /// The BYOK path only, extracted so `ModeResolver` can ask for it directly.
    static func resolveOwnKey(preferences: AIPreferences, session: URLSession = .shared) -> PetBrain {
        if preferences.providerID == "anthropic" {
            let key = Keychain.key(for: "anthropic") ?? ""
            return AnthropicBrain(model: preferences.anthropicModel, apiKey: key, session: session)
        }
        let key = Keychain.key(for: preferences.providerID)
            ?? Keychain.key(for: preferences.baseURL)
            ?? ""
        return OpenAICompatibleBrain(config: preferences.config, apiKey: key, session: session)
    }
}
