import Foundation

/// Whether the pet takes over the physical Touch Bar.
///
/// A system-modal bar **replaces** the whole bar, so brightness, sound, and Siri
/// are unavailable while it is shown. That is inherent to the API, not a bug, so
/// it is a user choice that persists across launches. Off leaves the system bar
/// exactly as macOS had it.
public enum TouchBarPetPreference {
    private static let key = "touchbar.petEnabled"

    public static var enabled: Bool {
        get {
            // Default off: taking over the bar is opt-in, matching the reference
            // implementation's behaviour.
            UserDefaults.standard.object(forKey: key) as? Bool ?? false
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
