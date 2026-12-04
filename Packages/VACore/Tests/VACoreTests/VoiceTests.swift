import XCTest
@testable import VACore

final class VoiceTests: XCTestCase {
    func test_language_detection_portuguese() {
        XCTAssertEqual(voiceLanguage(for: "O que está em cima da mesa à minha frente?"), "pt-PT")
    }

    func test_language_detection_english() {
        XCTAssertEqual(voiceLanguage(for: "What is the object on the table in front of me?"), "en-US")
    }

    func test_language_detection_undetermined_falls_back_to_portuguese() {
        XCTAssertEqual(voiceLanguage(for: ""), "pt-PT")
        XCTAssertEqual(voiceLanguage(for: "   "), "pt-PT")
        XCTAssertEqual(voiceLanguage(for: "123 !?"), "pt-PT")
    }

    func test_language_detection_short_text() {
        XCTAssertTrue(voiceLanguage(for: "ok") == "pt-PT" || voiceLanguage(for: "ok") == "en-US")
        XCTAssertEqual(voiceLanguage(for: "Obrigado"), "pt-PT")
    }

    func test_language_detection_unsupported_language_gives_supported_value() {
        let r = voiceLanguage(for: "Bonjour, où est la bouteille sur la table ?")
        XCTAssertTrue(["pt-PT", "en-US"].contains(r))
    }

    func test_language_detection_mixed_text_follows_majority() {
        XCTAssertEqual(voiceLanguage(for: "Isto é uma garrafa de água em cima da mesa, achas que é a bottle?"), "pt-PT")
    }
}
