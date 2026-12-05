import XCTest
@testable import VACore

final class SettingsTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let n = "test.\(UUID().uuidString)"; let d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); return d
    }

    func test_speech_language_default_and_persist() {
        XCTAssertEqual(AppSettings.defaultLanguage(preferred: "en-GB"), "en-US")
        XCTAssertEqual(AppSettings.defaultLanguage(preferred: "pt-PT"), "pt-PT")
        XCTAssertEqual(AppSettings.defaultLanguage(preferred: "fr-FR"), "pt-PT")
        XCTAssertEqual(AppSettings.defaultLanguage(preferred: nil), "pt-PT")
        let s = AppSettings(defaults: defaults())
        s.speechLanguage = "en-US"
        XCTAssertEqual(s.speechLanguage, "en-US")
    }

    func test_consent_false_then_true_after_grant() {
        let s = ConsentStore(defaults: defaults())
        XCTAssertFalse(s.hasConsented)
        XCTAssertThrowsError(try s.requireConsent())
        s.grant()
        XCTAssertTrue(s.hasConsented)
        XCTAssertNoThrow(try s.requireConsent())
    }

    func test_backendURL_default_set_and_validation() {
        let s = AppSettings(defaults: defaults())
        XCTAssertEqual(s.backendURL.absoluteString, "http://localhost:8000")
        s.backendURL = URL(string: "http://192.168.1.5:8000")!
        XCTAssertEqual(s.backendURL.absoluteString, "http://192.168.1.5:8000")
        XCTAssertNil(AppSettings.validate("not a url"))
        XCTAssertNil(AppSettings.validate("ftp://x.com"))
    }

    func test_normalize_adds_http_scheme() {
        XCTAssertEqual(AppSettings.normalize("192.168.1.10:8000")?.absoluteString, "http://192.168.1.10:8000")
        XCTAssertEqual(AppSettings.normalize(" https://a.b ")?.absoluteString, "https://a.b")
        XCTAssertNil(AppSettings.normalize(""))
        XCTAssertNil(AppSettings.normalize("ftp://x.com"))
    }
}
