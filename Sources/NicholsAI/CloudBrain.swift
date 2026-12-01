import Foundation
import NicholsKernel

/// Talks to the Ultimate Bar promo proxy. The upstream provider key lives on the
/// server, so nothing secret ships in the app (ADR-005, ADR-021).
public struct CloudBrain: PetBrain {
    public let kind: BrainKind = .cloud

    public struct Config: Sendable, Equatable {
        public var baseURL: URL
        public var language: AppLanguage

        public init(baseURL: URL, language: AppLanguage = .system) {
            self.baseURL = baseURL
            self.language = language
        }
    }

    private let config: Config
    private let deviceID: String
    private let session: URLSession

    public init(config: Config, deviceID: String, session: URLSession = .shared) {
        self.config = config
        self.deviceID = deviceID
        self.session = session
    }

    public func availability() async -> BrainAvailability {
        guard !deviceID.isEmpty else {
            return .unavailable("This Mac could not be given an anonymous device id.")
        }
        return .available
    }

    /// The proxy owns the persona, but the language hint is passed so replies match
    /// the user's choice.
    public func reply(to userText: String, context: PetContext) async throws -> [String] {
        var request = URLRequest(url: config.baseURL.appendingPathComponent("v1/reply"))
        request.httpMethod = "POST"
        // Longer than the proxy's 20s upstream budget, so the client always
        // receives the proxy's clean error instead of timing out itself.
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(deviceID, forHTTPHeaderField: "x-device-id")

        let body: [String: Any] = [
            "messages": [["role": "user", "content": userText]],
            "language": config.language.resolved().rawValue
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AIError("No response.") }

        switch http.statusCode {
        case 200:
            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let reply = json["reply"] as? String
            else { throw AIError("Unexpected response from the cloud service.") }
            return PersonaPrompt.chunk(reply)

        case 429:
            // Surface the limit honestly so the UI can explain rather than fail silently.
            let resets = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { $0?["resetsInSeconds"] as? Int }
            throw CloudError.dailyLimitReached(resetsInSeconds: resets)

        case 400:
            throw AIError("The cloud service rejected the request.")

        default:
            throw AIError("The cloud service is unavailable right now.")
        }
    }
}

public enum CloudError: LocalizedError, Equatable {
    case dailyLimitReached(resetsInSeconds: Int?)

    public var errorDescription: String? {
        switch self {
        case .dailyLimitReached(let seconds):
            if let seconds {
                let hours = max(1, Int((Double(seconds) / 3600).rounded()))
                return "Free messages used up. Resets in about \(hours) hour\(hours == 1 ? "" : "s")."
            }
            return "Free messages used up for today."
        }
    }
}

/// Stable, anonymous device identity for the free tier.
///
/// A random UUID minted on first use and stored in UserDefaults. It is not
/// derived from hardware, is not a login, and identifies no person — it only
/// keeps one Mac from consuming another's quota.
public enum DeviceIdentity {
    private static let key = "cloud.deviceID"

    public static func current(defaults: UserDefaults = .standard) -> String {
        if let existing = defaults.string(forKey: key), !existing.isEmpty {
            return existing
        }
        // Must satisfy the server's ^[A-Za-z0-9_-]{16,64}$ rule.
        let fresh = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        defaults.set(fresh, forKey: key)
        return fresh
    }

    /// Used by tests and by the reset action in settings.
    public static func rotate(defaults: UserDefaults = .standard) -> String {
        defaults.removeObject(forKey: key)
        return current(defaults: defaults)
    }
}
