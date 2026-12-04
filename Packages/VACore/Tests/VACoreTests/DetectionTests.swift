import XCTest
@testable import VACore

final class DetectionTests: XCTestCase {
    func test_viewRect_aspectFill_centersCrop() {
        let m = CoordinateMapper(viewSize: CGSize(width: 390, height: 844), imageSize: CGSize(width: 720, height: 1280))
        let r = m.viewRect(for: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertEqual(r.origin.x, -42.3, accuracy: 0.1)
        XCTAssertEqual(r.origin.y, 0, accuracy: 0.1)
        XCTAssertEqual(r.width, 474.7, accuracy: 0.1)
        XCTAssertEqual(r.height, 844, accuracy: 0.1)
    }

    func test_viewRect_nonTrivialBox() {
        let m = CoordinateMapper(viewSize: CGSize(width: 390, height: 844), imageSize: CGSize(width: 720, height: 1280))
        let r = m.viewRect(for: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertEqual(r.origin.x, -42.3 + 0.25 * 474.7, accuracy: 0.1)
        XCTAssertEqual(r.origin.y, 211, accuracy: 0.1)
        XCTAssertEqual(r.width, 237.35, accuracy: 0.1)
        XCTAssertEqual(r.height, 422, accuracy: 0.1)
    }

    func test_detections_below_minConfidence_are_dropped() {
        let box = CGRect(x: 0, y: 0, width: 1, height: 1)
        let all = [Detection(label: "a", confidence: 0.39, box: box),
                   Detection(label: "b", confidence: 0.4, box: box),
                   Detection(label: "c", confidence: 0.9, box: box)]
        XCTAssertEqual(filtered(all, minConfidence: 0.4).map(\.label), ["b", "c"])
    }

    func test_normalizedPoint_inverts_viewRect() {
        let m = CoordinateMapper(viewSize: CGSize(width: 390, height: 844), imageSize: CGSize(width: 720, height: 1280))
        let r = m.viewRect(for: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        let p = m.normalizedPoint(for: CGPoint(x: r.minX, y: r.minY))
        XCTAssertEqual(p.x, 0.25, accuracy: 0.001)
        XCTAssertEqual(p.y, 0.25, accuracy: 0.001)
    }

    func test_zero_imageSize_returns_zero() {
        let m = CoordinateMapper(viewSize: CGSize(width: 390, height: 844), imageSize: .zero)
        XCTAssertEqual(m.viewRect(for: CGRect(x: 0, y: 0, width: 1, height: 1)), .zero)
        XCTAssertEqual(m.normalizedPoint(for: CGPoint(x: 10, y: 10)), .zero)
    }
}
