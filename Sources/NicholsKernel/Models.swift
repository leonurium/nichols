import Foundation

public enum Species: String, Codable, CaseIterable, Sendable, Identifiable {
    case cat
    case dog
    case capybara
    case bear
    case monkey
    case rat

    public var id: String { rawValue }

    public var suggestedName: String {
        switch self {
        case .cat: return "Mochi"
        case .dog: return "Biscuit"
        case .capybara: return "Chonk"
        case .bear: return "Biscuit"
        case .monkey: return "Momo"
        case .rat: return "Pip"
        }
    }
}

public enum Personality: Equatable, Sendable {
    case lazy
    case hyper
    case grumpy
    case custom(String)

    public static let presets: [Personality] = [.lazy, .hyper, .grumpy]

    /// Multiplier applied to idle animation cycles. Lower is faster.
    public var tempo: Double {
        switch self {
        case .lazy: return 1.3
        case .hyper: return 0.7
        case .grumpy: return 1.1
        case .custom: return 1.0
        }
    }

    public var promptDescription: String {
        switch self {
        case .lazy: return "lazy, sleepy, and unbothered. You procrastinate charmingly."
        case .hyper: return "hyperactive, excitable, and easily distracted. You speak in short bursts."
        case .grumpy: return "grumpy but secretly affectionate. You complain first and soften second."
        case .custom(let text):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "curious and friendly." : trimmed
        }
    }

    public var isCustom: Bool {
        if case .custom = self { return true }
        return false
    }

    public var customText: String {
        if case .custom(let text) = self { return text }
        return ""
    }
}

extension Personality: Codable {
    private enum CodingKeys: String, CodingKey {
        case preset
        case custom
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let preset = try container.decodeIfPresent(String.self, forKey: .preset) ?? "lazy"
        switch preset {
        case "hyper": self = .hyper
        case "grumpy": self = .grumpy
        case "custom": self = .custom(try container.decodeIfPresent(String.self, forKey: .custom) ?? "")
        default: self = .lazy
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .lazy: try container.encode("lazy", forKey: .preset)
        case .hyper: try container.encode("hyper", forKey: .preset)
        case .grumpy: try container.encode("grumpy", forKey: .preset)
        case .custom(let text):
            try container.encode("custom", forKey: .preset)
            try container.encode(text, forKey: .custom)
        }
    }
}

public enum Mood: String, Sendable, CaseIterable {
    case happy
    case content
    case hungry
    case sleepy
    case dirty
    case lonely
    case critical
}

public enum Pose: String, Sendable, CaseIterable {
    case rest
    case happy
    case hungry
    case sleepy
    case sleeping
    case dirty
    case sad
    case eating
    case pooping
    case playing
}
