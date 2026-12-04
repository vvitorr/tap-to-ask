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

    /// http(s) URL with a host, else nil.
    public static func validate(_ s: String) -> URL? {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespaces)),
              ["http", "https"].contains(u.scheme?.lowercased()), u.host?.isEmpty == false else { return nil }
        return u
    }
}
