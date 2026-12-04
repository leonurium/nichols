import Foundation

public extension Species {
    /// Localized display name. `rawValue` is a stable identifier and must never
    /// be shown to users.
    var displayName: String {
        switch self {
        case .cat: return L(LocKey.speciesCat)
        case .capybara: return L(LocKey.speciesCapybara)
        case .bear: return L(LocKey.speciesBear)
        }
    }
}

public extension Personality {
    var displayName: String {
        switch self {
        case .lazy: return L(LocKey.personalityLazy)
        case .hyper: return L(LocKey.personalityHyper)
        case .grumpy: return L(LocKey.personalityGrumpy)
        case .custom: return L(LocKey.personalityCustom)
        }
    }
}
