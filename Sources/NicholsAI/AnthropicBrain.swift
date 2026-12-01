import Foundation
import NicholsKernel

public struct AnthropicBrain: PetBrain {
    public let kind: BrainKind = .anthropic

    private let model: String
    private let apiKey: String
    private let session: URLSession
    private let baseURL = "https://api.anthropic.com/v1/messages"

    public init(model: String = "claude-3-5-haiku-latest", apiKey: String, session: URLSession = .shared) {
        self.model = model
        self.apiKey = apiKey
        self.session = session
    }

    public func availability() async -> BrainAvailability {
        guard !apiKey.isEmpty else { return .unavailable("No API key set.") }
        return .available
    }

    public func reply(to userText: String, context: PetContext) async throws -> [String] {
        guard let url = URL(string: baseURL) else { throw AIError("Invalid URL.") }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 120,
            "temperature": 0.9,
            "system": PersonaPrompt.system(for: context),
            "messages": [
                ["role": "user", "content": userText]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AIError("No response.") }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8)?.prefix(180) ?? ""
            throw AIError("Provider returned \(http.statusCode). \(detail)")
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]],
            let first = content.first,
            let text = first["text"] as? String
        else {
            throw AIError("Unexpected provider response shape.")
        }

        let bubbles = PersonaPrompt.chunk(text)
        return bubbles.isEmpty ? [text] : bubbles
    }
}

/// Last-resort brain: never fails, never networks. Uses the bundled line pool.
public struct ScriptedBrain: PetBrain {
    public let kind: BrainKind = .scripted
    private let language: AppLanguage

    public init(language: AppLanguage) {
        self.language = language
    }

    public func availability() async -> BrainAvailability { .available }

    public func reply(to userText: String, context: PetContext) async throws -> [String] {
        let key = context.mood.lineKey
        let pick = userText.utf8.count
        return [LinePool.line(for: key, language: language, seed: pick)]
    }
}
