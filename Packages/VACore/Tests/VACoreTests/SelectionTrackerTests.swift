import XCTest
@testable import VACore

final class SelectionTrackerTests: XCTestCase {
    private let a = Track(id: 1, label: "x", confidence: 0.9, box: CGRect(x: 0, y: 0, width: 0.2, height: 0.2))

    func test_selection_survives_gap_shorter_than_grace() {
        var s = SelectionTracker()
        s.select(a)
        for _ in 0..<4 { s.update(tracks: []) }
        XCTAssertEqual(s.selectedID, 1)
    }

    func test_selection_cleared_after_grace_frames() {
        var s = SelectionTracker()
        s.select(a)
        for _ in 0..<5 { s.update(tracks: []) }
        XCTAssertNil(s.selectedID)
    }

    func test_reappearing_id_resets_counter() {
        var s = SelectionTracker()
        s.select(a)
        for _ in 0..<4 { s.update(tracks: []) }
        XCTAssertEqual(s.update(tracks: [a]), a)
        for _ in 0..<4 { s.update(tracks: []) }
        XCTAssertEqual(s.selectedID, 1)
    }

    func test_tap_empty_clears_immediately() {
        var s = SelectionTracker()
        s.select(a)
        s.select(nil)
        XCTAssertNil(s.selectedID)
    }
}
