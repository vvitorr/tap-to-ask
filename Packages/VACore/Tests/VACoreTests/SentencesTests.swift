import XCTest
@testable import VACore

final class SentencesTests: XCTestCase {
    private func first(_ s: String) -> String? { sentenceBreak(in: s).map { String(s[..<$0]) } }

    func test_cuts_at_sentence_end_followed_by_space() {
        XCTAssertEqual(first("É uma chávena. Está na mesa"), "É uma chávena.")
        XCTAssertEqual(first("Quê? Sim!"), "Quê?")
    }

    func test_newline_ends_a_sentence_so_the_name_line_is_spoken_first() {
        XCTAssertEqual(first("Chávena\nÉ branca"), "Chávena\n")
    }

    func test_incomplete_or_decimal_is_not_cut() {
        XCTAssertNil(first("Ainda a escrever"))
        XCTAssertNil(first("Acabou aqui.")) // may continue: wait for the next character
        XCTAssertNil(first("Versão 3.5 estável"))
    }
}
