import XCTest
@testable import VACore

final class TrackerTests: XCTestCase {
    private func det(_ x: CGFloat, label: String = "person", _ y: CGFloat = 0.1, _ w: CGFloat = 0.3, _ h: CGFloat = 0.3) -> Detection {
        Detection(label: label, confidence: 0.9, box: CGRect(x: x, y: y, width: w, height: h))
    }
    private func track(_ id: Int, _ box: CGRect) -> Track { Track(id: id, label: "x", confidence: 0.9, box: box) }

    func test_id_is_stable_across_frames_when_box_moves_slightly() {
        let t = Tracker(minHits: 1, smoothing: 1)
        let a = t.update([det(0.1)])
        let b = t.update([det(0.12)])
        XCTAssertEqual(a.first?.id, 1)
        XCTAssertEqual(b.first?.id, 1)
        XCTAssertEqual(b.first?.box.minX ?? 0, 0.12, accuracy: 0.0001)
    }

    func test_track_coasts_through_missed_frames_then_is_forgotten() {
        let t = Tracker(maxMisses: 2, minHits: 1)
        XCTAssertEqual(t.update([det(0.1)]).first?.id, 1)
        XCTAssertEqual(t.update([]).first?.id, 1) // missed frame: the box stays, no flicker
        XCTAssertEqual(t.update([]).first?.id, 1)
        XCTAssertEqual(t.update([det(0.1)]).first?.id, 1) // back within maxMisses keeps the id
        XCTAssertEqual(t.update([]).count, 1)
        XCTAssertEqual(t.update([]).count, 1)
        XCTAssertTrue(t.update([]).isEmpty) // more than maxMisses: forgotten
        XCTAssertEqual(t.update([det(0.1)]).first?.id, 2)
    }

    func test_new_object_needs_minHits_and_one_frame_noise_never_shows() {
        let t = Tracker() // minHits 2
        XCTAssertTrue(t.update([det(0.1)]).isEmpty)
        XCTAssertEqual(t.update([det(0.1)]).first?.id, 1)
        let n = Tracker()
        XCTAssertTrue(n.update([det(0.5)]).isEmpty)
        XCTAssertTrue(n.update([]).isEmpty) // a single-frame blip is dropped
    }

    func test_box_is_smoothed_toward_new_detection() {
        let t = Tracker(minHits: 1, smoothing: 0.5)
        _ = t.update([det(0.1)])
        XCTAssertEqual(t.update([det(0.2)]).first?.box.minX ?? 0, 0.15, accuracy: 0.0001)
    }

    func test_new_object_gets_new_id() {
        let t = Tracker(minHits: 1)
        _ = t.update([det(0.0)])
        let r = t.update([det(0.0), det(0.6), det(0.0, label: "dog")])
        XCTAssertEqual(r.map(\.id), [1, 2, 3])
    }

    func test_tap_on_overlap_picks_smallest_box() {
        let big = track(1, CGRect(x: 0, y: 0, width: 0.8, height: 0.8))
        let small = track(2, CGRect(x: 0.3, y: 0.3, width: 0.2, height: 0.2))
        XCTAssertEqual(VACore.track(at: CGPoint(x: 0.4, y: 0.4), in: [big, small])?.id, 2)
        XCTAssertEqual(VACore.track(at: CGPoint(x: 0.1, y: 0.1), in: [big, small])?.id, 1)
    }

    func test_tap_outside_returns_nil() {
        let a = track(1, CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
        XCTAssertNil(VACore.track(at: CGPoint(x: 0.9, y: 0.9), in: [a]))
    }
}
