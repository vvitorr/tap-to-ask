import XCTest
@testable import VACore

final class SentencesTests: XCTestCase {
    private func first(_ s: String) -> String? { sentenceBreak(in: s).map { String(s[..<$0]) } }

    func test_cuts_at_sentence_end_followed_by_space() {
        XCTAssertEqual(first("É uma chávena branca. Está na mesa"), "É uma chávena branca.")
        XCTAssertEqual(first("Isto é uma garrafa? Sim!"), "Isto é uma garrafa?")
    }

    func test_newline_ends_a_sentence_so_the_name_line_is_spoken_first() {
        XCTAssertEqual(first("Chávena\nÉ branca"), "Chávena\n")
    }

    func test_incomplete_or_decimal_is_not_cut() {
        XCTAssertNil(first("Ainda a escrever"))
        XCTAssertNil(first("Isto acabou mesmo aqui.")) // may continue: wait for the next character
        XCTAssertNil(first("Versão 3.5 estável e rápida"))
    }

    func test_short_abbreviations_do_not_cut() {
        XCTAssertNil(first("Sr. Silva está aqui"))
        XCTAssertEqual(first("1. Garrafa de água azul. Depois"), "1. Garrafa de água azul.")
    }

    func test_cuts_after_a_closing_quote_or_bracket() {
        XCTAssertEqual(first("Diz \"Água das Pedras.\" Depois"), "Diz \"Água das Pedras.\"")
        XCTAssertEqual(first("É um comando (PS5.) Serve"), "É um comando (PS5.)")
    }
}
