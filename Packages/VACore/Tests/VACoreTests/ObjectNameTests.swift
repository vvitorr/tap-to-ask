import XCTest
@testable import VACore

final class ObjectNameTests: XCTestCase {
    func test_first_line_is_the_name_and_the_rest_the_body() {
        let r = splitObjectName("**Comando de consola**\nUm DualSense branco.")
        XCTAssertEqual(r.name, "Comando de consola")
        XCTAssertEqual(r.body, "Um DualSense branco.")
    }

    func test_no_name_until_the_first_line_is_complete() {
        let r = splitObjectName("Comando de con")
        XCTAssertNil(r.name)
        XCTAssertEqual(r.body, "")
    }

    func test_leading_blank_lines_are_ignored() {
        XCTAssertEqual(splitObjectName("\n\nGarrafa\nDe água.").name, "Garrafa")
    }

    func test_a_sentence_on_line_one_is_not_a_name() {
        let r = splitObjectName("Isto é uma garrafa de água azul pousada na mesa da sala.\nMais texto")
        XCTAssertNil(r.name)
        XCTAssertEqual(r.body, "Mais texto")
    }
}
