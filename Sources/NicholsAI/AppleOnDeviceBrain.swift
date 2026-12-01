import Foundation
import NicholsKernel
#if canImport(FoundationModels)
@_weakLinked import FoundationModels
#endif

/// Apple Intelligence, when the hardware and OS allow it. Zero network.
///
/// `FoundationModels` is weak-linked and only reachable behind an availability
/// check, so this file compiles and runs on macOS 13 / Intel while still using
/// the on-device model on eligible Apple silicon.
public struct AppleOnDeviceBrain: PetBrain {
    public let kind: BrainKind = .appleOnDevice

    public init() {}

    public func availability() async -> BrainAvailability {
        #if canImport(FoundationModels)
        guard #available(macOS 26.0, *) else {
            return .unavailable("Needs macOS 26 or later.")
        }
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(let reason):
            return .unavailable(Self.describe(reason))
        }
        #else
        return .unavailable("This build has no on-device model support.")
        #endif
    }

    public func reply(to userText: String, context: PetContext) async throws -> [String] {
        #if canImport(FoundationModels)
        guard #available(macOS 26.0, *) else {
            throw AIError("On-device model requires macOS 26 or later.")
        }
        guard SystemLanguageModel.default.isAvailable else {
            throw AIError("Apple Intelligence is not available right now.")
        }

        let session = LanguageModelSession(
            model: .default,
            instructions: PersonaPrompt.system(for: context)
        )
        let options = GenerationOptions(temperature: 0.9, maximumResponseTokens: 120)
        do {
            let response = try await session.respond(to: userText, options: options)
            let bubbles = PersonaPrompt.chunk(response.content)
            return bubbles.isEmpty ? [response.content] : bubbles
        } catch {
            throw AIError("On-device reply failed: \(error.localizedDescription)")
        }
        #else
        throw AIError("On-device model is unavailable in this build.")
        #endif
    }

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func describe(_ reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "This Mac is not eligible for Apple Intelligence."
        case .appleIntelligenceNotEnabled:
            return "Enable Apple Intelligence in System Settings."
        case .modelNotReady:
            return "The on-device model is still downloading."
        @unknown default:
            return "On-device model is unavailable."
        }
    }
    #endif
}
