import Foundation

/// The app-level action vocabulary shared by every capability reducer.
///
/// Lives in the kernel deliberately: it is a pure value type, so declaring it
/// requires no TCA dependency. Capabilities pattern-match on the subset they
/// own and ignore the rest, which keeps them decoupled from each other — adding
/// an action does not force every capability to change.
public enum AppAction: Equatable, Sendable {
    // Needs
    case advance(to: Date)
    // Feeding — carries the instant so poop can be stamped without reaching for
    // an ambient clock inside a reducer.
    case feed(at: Date)
    // Play / playfulness
    case play
    // Hygiene
    case clean
    case removePoop(UUID)
    // Rest
    case sleep
    case wake
    // Chat
    case talk
    // Identity
    case poke
    case setSpecies(Species)
    case setName(String)
    case setPersonality(Personality)
}
