import Foundation
import NicholsKernel
import Security

public enum Keychain {
    private static let service = "\(Brand.bundleIdentifier).ai"

    public static func setKey(_ key: String, for provider: String) {
        let account = provider
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        guard !key.isEmpty else { return }
        query[kSecValueData as String] = Data(key.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(query as CFDictionary, nil)
    }

    public static func key(for provider: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8)
        else { return nil }
        return key
    }

    public static func deleteKey(for provider: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// User-facing AI preferences. Stored in UserDefaults; keys live in the Keychain.
public struct AIPreferences: Sendable, Equatable {
    public var preferOnDevice: Bool
    /// Use Ultimate Bar's own free cloud tier. No account, no key (ADR-021).
    public var useCloud: Bool
    public var providerID: String
    public var baseURL: String
    public var model: String
    public var anthropicModel: String
    public var language: AppLanguage

    public init(
        preferOnDevice: Bool = true,
        useCloud: Bool = false,
        providerID: String = "openai",
        baseURL: String = "https://api.openai.com/v1",
        model: String = "gpt-4o-mini",
        anthropicModel: String = "claude-3-5-haiku-latest",
        language: AppLanguage = .system
    ) {
        self.preferOnDevice = preferOnDevice
        self.useCloud = useCloud
        self.providerID = providerID
        self.baseURL = baseURL
        self.model = model
        self.anthropicModel = anthropicModel
        self.language = language
    }

    public var config: AIProviderConfig {
        AIProviderConfig(
            providerID: providerID,
            displayName: AIProviderConfig.presets.first { $0.providerID == providerID }?.displayName ?? providerID,
            baseURL: baseURL,
            model: model,
            requiresKey: AIProviderConfig.presets.first { $0.providerID == providerID }?.requiresKey ?? true
        )
    }
}

public struct BrainResolver {
    /// Availability-ordered selection: on-device → BYOK → scripted.
    /// Re-evaluated per call because Apple Intelligence can be toggled at runtime.
    public static func resolve(
        preferences: AIPreferences,
        session: URLSession = .shared
    ) async -> PetBrain {
        if preferences.preferOnDevice {
            let onDevice = AppleOnDeviceBrain()
            if await onDevice.availability().isAvailable {
                return onDevice
            }
        }

        if preferences.providerID == "anthropic" {
            let key = Keychain.key(for: "anthropic") ?? ""
            let brain = AnthropicBrain(model: preferences.anthropicModel, apiKey: key, session: session)
            if await brain.availability().isAvailable {
                return brain
            }
        } else {
            let key = Keychain.key(for: preferences.providerID)
                ?? Keychain.key(for: preferences.baseURL)
                ?? ""
            let brain = OpenAICompatibleBrain(config: preferences.config, apiKey: key, session: session)
            if await brain.availability().isAvailable {
                return brain
            }
        }

        return ScriptedBrain(language: preferences.language)
    }
}
