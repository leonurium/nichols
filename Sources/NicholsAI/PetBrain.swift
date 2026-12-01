import Foundation
import NicholsKernel
#if canImport(FoundationModels)
@_weakLinked import FoundationModels
#endif

public enum BrainKind: String, Sendable, Equatable {
    case appleOnDevice
    case cloud
    case openAICompatible
    case anthropic
    case scripted
}

public enum BrainAvailability: Sendable, Equatable {
    case available
    case unavailable(String)

    public var isAvailable: Bool { self == .available }
}

/// Context handed to any brain. Kept small on purpose: the bubble is one line.
public struct PetContext: Sendable {
    public let name: String
    public let species: Species
    public let personality: Personality
    public let satiety: Double
    public let energy: Double
    public let hygiene: Double
    public let happiness: Double
    public let mood: Mood
    public let isSleeping: Bool
    public let language: AppLanguage
    public let daysTogether: Int

    public init(
        name: String, species: Species, personality: Personality,
        satiety: Double, energy: Double, hygiene: Double, happiness: Double,
        mood: Mood, isSleeping: Bool, language: AppLanguage, daysTogether: Int
    ) {
        self.name = name
        self.species = species
        self.personality = personality
        self.satiety = satiety
        self.energy = energy
        self.hygiene = hygiene
        self.happiness = happiness
        self.mood = mood
        self.isSleeping = isSleeping
        self.language = language
        self.daysTogether = daysTogether
    }
}

public struct AIError: LocalizedError {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public protocol PetBrain: Sendable {
    var kind: BrainKind { get }
    func availability() async -> BrainAvailability
    /// Returns one or more bubble strings, already chunked for a single-line bar.
    func reply(to userText: String, context: PetContext) async throws -> [String]
}

/// Shared persona text so every provider behaves the same way.
public enum PersonaPrompt {
    public static func system(for context: PetContext) -> String {
        let languageInstruction: String
        switch context.language.resolved() {
        case .id: languageInstruction = "Reply in Bahasa Indonesia."
        default: languageInstruction = "Reply in English."
        }

        return """
        You are \(context.name), a \(context.species.rawValue) living on the Touch Bar of a MacBook.
        Personality: \(context.personality.promptDescription)
        You have been together \(context.daysTogether) day(s).
        Current state — satiety \(Int(context.satiety)), energy \(Int(context.energy)), \
        hygiene \(Int(context.hygiene)), happiness \(Int(context.happiness)), mood: \(context.mood.rawValue)\(context.isSleeping ? ", asleep" : "").
        Rules:
        - Reply in at most 2 short sentences, under 140 characters total.
        - Stay in character as a small pet. Never mention being an AI, a model, or a program.
        - React to how you feel when it is relevant, but do not recite your stats.
        - \(languageInstruction)
        """
    }

    /// Splits a model reply into bar-sized bubbles.
    public static func chunk(_ text: String, maxCharacters: Int = 58) -> [String] {
        let cleaned = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count > maxCharacters else { return cleaned.isEmpty ? [] : [cleaned] }

        var chunks: [String] = []
        var remaining = Substring(cleaned)
        while !remaining.isEmpty, chunks.count < 3 {
            if remaining.count <= maxCharacters {
                chunks.append(String(remaining).trimmingCharacters(in: .whitespaces))
                break
            }
            let window = remaining.prefix(maxCharacters)
            let splitIndex = window.lastIndex(of: " ")
                ?? window.lastIndex(of: ".")
                ?? window.endIndex
            let piece = remaining[..<splitIndex].trimmingCharacters(in: .whitespaces)
            if !piece.isEmpty { chunks.append(piece) }
            remaining = remaining[splitIndex...].drop { $0 == " " }
        }
        return chunks
    }
}
