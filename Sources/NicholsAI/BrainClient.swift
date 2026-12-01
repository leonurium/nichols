import ComposableArchitecture
import Foundation
import NicholsKernel

/// Injected AI brain. Keeps reducers and the app model free of network details,
/// and lets tests run without a key or a live endpoint.
@DependencyClient
public struct BrainClient: Sendable {
    /// Resolve the best available brain and ask it to reply.
    public var reply: @Sendable (
        _ userText: String,
        _ context: PetContext
    ) async throws -> [String]

    /// Which brain would be used right now, and why it is or is not available.
    public var status: @Sendable () async -> BrainStatus = {
        BrainStatus(kind: .scripted, detail: "not configured")
    }
}

public struct BrainStatus: Sendable, Equatable {
    public var kind: BrainKind
    public var detail: String

    public init(kind: BrainKind, detail: String) {
        self.kind = kind
        self.detail = detail
    }

    public var display: String {
        kind == .scripted ? "Scripted mode" : "\(BrainStatusName.of(kind)) · \(detail)"
    }
}

public enum BrainStatusName {
    public static func of(_ kind: BrainKind) -> String {
        switch kind {
        case .appleOnDevice: return "On-device"
        case .cloud: return "Ultimate Bar Cloud"
        case .openAICompatible: return "OpenAI-compatible"
        case .anthropic: return "Anthropic"
        case .scripted: return "Scripted mode"
        }
    }
}

extension BrainClient: DependencyKey {
    public static var liveValue: BrainClient {
        BrainClient(
            reply: { userText, context in
                let outcome = await currentOutcome()
                return try await outcome.brain.reply(to: userText, context: context)
            },
            status: {
                let outcome = await currentOutcome()
                let availability = await outcome.brain.availability()
                switch availability {
                case .available:
                    return BrainStatus(kind: outcome.brain.kind, detail: "ready")
                case .unavailable(let reason):
                    return BrainStatus(kind: outcome.brain.kind, detail: reason)
                }
            }
        )
    }

    /// Resolves the three-mode choice into a concrete brain, including the cloud
    /// fallback path. Kept in one place so `reply` and `status` can never disagree.
    static func currentOutcome() async -> ModeResolver.Outcome {
        await ModeResolver.resolve(
            preferences: AIPreferencesStore.load(),
            cloudBaseURL: Brand.cloudProxyURL,
            deviceID: DeviceIdentity.current()
        )
    }

    /// Never calls the network. Used by tests and by previews.
    public static var testValue: BrainClient {
        BrainClient(
            reply: { _, context in
                ["test reply for \(context.mood.rawValue)"] },
            status: { BrainStatus(kind: .scripted, detail: "test") }
        )
    }
}

public extension DependencyValues {
    var brain: BrainClient {
        get { self[BrainClient.self] }
        set { self[BrainClient.self] = newValue }
    }
}

/// Thin reader for the user's AI preferences. Kept separate from the client so
/// the client's closures stay free of storage concerns.
public enum AIPreferencesStore {
    public static func load() -> AIPreferences {
        let defaults = UserDefaults.standard
        var prefs = AIPreferences()
        prefs.preferOnDevice = defaults.object(forKey: "ai.preferOnDevice") as? Bool ?? true
        prefs.useCloud = defaults.object(forKey: "ai.useCloud") as? Bool ?? false
        prefs.providerID = defaults.string(forKey: "ai.providerID") ?? prefs.providerID
        prefs.baseURL = defaults.string(forKey: "ai.baseURL") ?? prefs.baseURL
        prefs.model = defaults.string(forKey: "ai.model") ?? prefs.model
        prefs.anthropicModel = defaults.string(forKey: "ai.anthropicModel") ?? prefs.anthropicModel
        prefs.language = AppLanguage(rawValue: defaults.string(forKey: "ai.language") ?? "") ?? .system
        return prefs
    }
}
