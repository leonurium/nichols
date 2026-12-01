import Foundation

/// Product identity. Brand lives here and nowhere else, so a rename touches one file.
public enum Brand {
    public static let displayName = "Ultimate Bar"
    public static let codename = "nichols"
    public static let version = "0.0.1"
    public static let bundleIdentifier = "com.leonurium.nichols"
    /// Base URL for the promo key proxy (ADR-005, ADR-021).
    ///
    /// Nil disables the free cloud tier in the UI, so the app degrades to
    /// on-device / bring-your-own-key rather than offering an option that cannot
    /// work.
    public static let cloudProxyURL: URL? = URL(string: "https://ultimate-bar-proxy.lool.workers.dev")
}
