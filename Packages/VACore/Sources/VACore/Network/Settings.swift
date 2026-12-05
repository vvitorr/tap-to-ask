import Foundation

/// Privacy consent for sending images off-device. Gate every send with `requireConsent()`.
public struct ConsentStore: @unchecked Sendable {
    public static let key = "privacy.consent.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var hasConsented: Bool { defaults.bool(forKey: Self.key) }
    public func grant() { defaults.set(true, forKey: Self.key) }
    /// Throws unless the user consented; nothing may be sent before.
    public func requireConsent() throws { if !hasConsented { throw ConsentError.notGranted } }
}

public enum ConsentError: Error, Equatable { case notGranted }

public struct AppSettings: @unchecked Sendable {
    public static let key = "backend.url"
    public static let defaultURL = URL(string: "http://localhost:8000")!
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var backendURL: URL {
        get { defaults.string(forKey: Self.key).flatMap(Self.validate) ?? Self.defaultURL }
        nonmutating set { defaults.set(newValue.absoluteString, forKey: Self.key) }
    }

    public static let languageKey = "speech.language"

    /// Speech recognition locale id: "pt-PT" or "en-US". Default from the device language.
    public var speechLanguage: String {
        get { defaults.string(forKey: Self.languageKey).flatMap { ["pt-PT", "en-US"].contains($0) ? $0 : nil }
              ?? Self.defaultLanguage(preferred: Locale.preferredLanguages.first) }
        nonmutating set { defaults.set(newValue, forKey: Self.languageKey) }
    }

    /// English device language -> "en-US", anything else -> "pt-PT".
    public static func defaultLanguage(preferred: String?) -> String {
        preferred?.lowercased().hasPrefix("en") == true ? "en-US" : "pt-PT"
    }

    /// Adds "http://" when the user typed only "192.168.1.10:8000", then validates.
    public static func normalize(_ s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespaces)
        return validate(t.contains("://") ? t : "http://" + t)
    }

    /// http(s) URL with a host, else nil.
    public static func validate(_ s: String) -> URL? {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespaces)),
              ["http", "https"].contains(u.scheme?.lowercased()), u.host?.isEmpty == false else { return nil }
        return u
    }
}
