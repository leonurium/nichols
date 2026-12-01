import Foundation
import NicholsKernel

public struct AIProviderConfig: Sendable, Equatable {
    public var providerID: String
    public var displayName: String
    public var baseURL: String
    public var model: String
    public var requiresKey: Bool

    public init(providerID: String, displayName: String, baseURL: String, model: String, requiresKey: Bool) {
        self.providerID = providerID
        self.displayName = displayName
        self.baseURL = baseURL
        self.model = model
        self.requiresKey = requiresKey
    }

    public static let presets: [AIProviderConfig] = [
        AIProviderConfig(providerID: "openai", displayName: "OpenAI",
                         baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini", requiresKey: true),
        AIProviderConfig(providerID: "groq", displayName: "Groq",
                         baseURL: "https://api.groq.com/openai/v1", model: "llama-3.3-70b-versatile", requiresKey: true),
        AIProviderConfig(providerID: "openrouter", displayName: "OpenRouter",
                         baseURL: "https://openrouter.ai/api/v1", model: "openai/gpt-4o-mini", requiresKey: true),
        AIProviderConfig(providerID: "deepseek", displayName: "DeepSeek",
                         baseURL: "https://api.deepseek.com/v1", model: "deepseek-chat", requiresKey: true),
        AIProviderConfig(providerID: "ollama", displayName: "Ollama (local)",
                         baseURL: "http://localhost:11434/v1", model: "llama3.2", requiresKey: false),
        AIProviderConfig(providerID: "lmstudio", displayName: "LM Studio (local)",
                         baseURL: "http://localhost:1234/v1", model: "local-model", requiresKey: false)
    ]
}

/// Any endpoint that speaks the OpenAI chat-completions shape.
public struct OpenAICompatibleBrain: PetBrain {
    public let kind: BrainKind = .openAICompatible

    private let config: AIProviderConfig
    private let apiKey: String
    private let session: URLSession

    public init(config: AIProviderConfig, apiKey: String, session: URLSession = .shared) {
        self.config = config
        self.apiKey = apiKey
        self.session = session
    }

    public func availability() async -> BrainAvailability {
        guard let url = URL(string: config.baseURL), url.scheme != nil else {
            return .unavailable("Base URL is not valid.")
        }
        if config.requiresKey, apiKey.isEmpty {
            return .unavailable("No API key set.")
        }
        return .available
    }

    public func reply(to userText: String, context: PetContext) async throws -> [String] {
        guard let url = URL(string: config.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                            + "/chat/completions") else {
            throw AIError("Invalid base URL.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": config.model,
            "messages": [
                ["role": "system", "content": PersonaPrompt.system(for: context)],
                ["role": "user", "content": userText]
            ],
            "max_tokens": 120,
            "temperature": 0.9
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIError("No response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8)?.prefix(180) ?? ""
            throw AIError("Provider returned \(http.statusCode). \(detail)")
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String
        else {
            throw AIError("Unexpected provider response shape.")
        }

        let bubbles = PersonaPrompt.chunk(content)
        return bubbles.isEmpty ? [content] : bubbles
    }
}
