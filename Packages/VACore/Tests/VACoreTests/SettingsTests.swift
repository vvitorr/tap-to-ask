import XCTest
@testable import VACore

final class SettingsTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let n = "test.\(UUID().uuidString)"; let d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); return d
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
}
