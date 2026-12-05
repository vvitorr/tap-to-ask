import CoreGraphics
import CoreVideo
import XCTest
@testable import VACore

private final class FakeClient: AskClienting, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [AskRequest] = []
    var error: Error?
    var failAfterDelta: Error?
    var requests: [AskRequest] { lock.withLock { _requests } }
    func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error> {
        lock.withLock { _requests.append(r) }
        let e = error, f = failAfterDelta
        return AsyncThrowingStream { c in
            if let f { c.yield("ola"); c.finish(throwing: f) } else if let e { c.finish(throwing: e) } else { c.yield("ola"); c.finish() }
        }
    }
}

final class AskCoordinatorTests: XCTestCase {
    private let frame = ImageTestSupport.solid(200, 100)
    private func track(_ id: Int, _ box: CGRect) -> Track { Track(id: id, label: "cup", confidence: 0.9, box: box) }
    private func drain(_ s: AsyncThrowingStream<String, Error>) async throws -> String {
        var out = ""; for try await d in s { out += d }; return out
    }

    func test_without_selection_uses_full_frame() async throws {
        let c = FakeClient(), k = AskCoordinator(client: c)
        _ = try await drain(k.ask(question: "q", selected: nil, tracks: [track(1, CGRect(x: 0, y: 0, width: 0.5, height: 0.5))], frame: frame))
        XCTAssertEqual(c.requests[0].crop.width, 200); XCTAssertEqual(c.requests[0].crop.height, 100)
        XCTAssertNil(c.requests[0].selectedIndex); XCTAssertNil(c.requests[0].frame)
    }

    func test_with_selection_uses_cropped_track_box() async throws {
        let c = FakeClient(), k = AskCoordinator(client: c)
        let t = [track(1, CGRect(x: 0, y: 0, width: 0.1, height: 0.1)), track(2, CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))]
        _ = try await drain(k.ask(question: "q", selected: t[1], tracks: t, frame: frame))
        XCTAssertEqual(c.requests[0].crop.width, 100); XCTAssertEqual(c.requests[0].crop.height, 50)
        XCTAssertEqual(c.requests[0].selectedIndex, 0)
        XCTAssertEqual(c.requests[0].detections.map(\.id), [2]) // only the tapped object is sent
        XCTAssertNil(c.requests[0].frame)
    }

    func test_language_is_sent_with_every_request_and_defaults_to_portuguese() async throws {
        let c = FakeClient(), k = AskCoordinator(client: c)
        _ = try await drain(k.ask(question: "q", selected: nil, tracks: [], frame: frame))
        _ = try await drain(k.ask(question: "q", selected: nil, tracks: [], frame: frame, language: "en-US"))
        XCTAssertEqual(c.requests.map(\.language), ["pt-PT", "en-US"])
    }

    func test_question_during_selection_gap_uses_full_frame() async throws {
        var sel = SelectionTracker(grace: 5)
        let t = track(1, CGRect(x: 0, y: 0, width: 0.5, height: 0.5))
        sel.select(t)
        let gap = sel.update(tracks: [])  // selected id kept (selectedID != nil) but the track is absent
        XCTAssertNotNil(sel.selectedID); XCTAssertNil(gap)
        let c = FakeClient(), k = AskCoordinator(client: c)
        _ = try await drain(k.ask(question: "q", selected: gap, tracks: [], frame: frame))
        XCTAssertEqual(c.requests[0].crop.width, 200); XCTAssertNil(c.requests[0].selectedIndex)
    }

    func test_same_sessionID_across_questions_until_reset() async throws {
        let c = FakeClient(), k = AskCoordinator(client: c)
        _ = try await drain(k.ask(question: "a", selected: nil, tracks: [], frame: frame))
        _ = try await drain(k.ask(question: "b", selected: nil, tracks: [], frame: frame))
        k.newConversation()
        _ = try await drain(k.ask(question: "c", selected: nil, tracks: [], frame: frame))
        XCTAssertEqual(c.requests[0].sessionID, c.requests[1].sessionID)
        XCTAssertNotEqual(c.requests[1].sessionID, c.requests[2].sessionID)
    }

    func test_backend_error_does_not_stop_detection() async throws {
        let c = FakeClient(); c.failAfterDelta = AskError.server("falhou")
        let k = AskCoordinator(client: c)
        var sel = SelectionTracker(), seen = ""
        let t = track(1, CGRect(x: 0, y: 0, width: 0.5, height: 0.5))
        sel.select(t); _ = sel.update(tracks: [t])
        let before = sel
        let id = k.sessionID
        do { for try await d in k.ask(question: "q", selected: t, tracks: [t], frame: frame) { seen += d }; XCTFail("no error") }
        catch { XCTAssertEqual(error as? AskError, .server("falhou")) }
        XCTAssertEqual(seen, "ola")  // the error came mid-stream
        XCTAssertEqual(sel.selectedID, before.selectedID)  // pipeline state untouched
        XCTAssertEqual(sel.update(tracks: [t])?.id, 1)
        // same coordinator recovers, same session
        c.failAfterDelta = nil
        let again = try await drain(k.ask(question: "q2", selected: t, tracks: [t], frame: frame))
        XCTAssertEqual(again, "ola")
        XCTAssertEqual(c.requests.map(\.sessionID), [id, id])
    }

    func test_generation_gate_makes_old_tokens_stale() {
        var g = GenerationGate()
        let a = g.next()
        XCTAssertTrue(g.isCurrent(a))
        let b = g.next()
        XCTAssertFalse(g.isCurrent(a)); XCTAssertTrue(g.isCurrent(b))
        g.invalidate()
        XCTAssertFalse(g.isCurrent(b))
    }

    func test_consent_error_surfaces_to_caller() async {
        let c = FakeClient(); c.error = ConsentError.notGranted
        let k = AskCoordinator(client: c)
        do { _ = try await drain(k.ask(question: "q", selected: nil, tracks: [], frame: frame)); XCTFail() }
        catch { XCTAssertEqual(error as? ConsentError, .notGranted) }
    }

    func test_cgImage_from_pixel_buffer() {
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 32, kCVPixelFormatType_32BGRA, nil, &pb)
        let img = ImageCropper.cgImage(from: pb!)
        XCTAssertEqual(img?.width, 64); XCTAssertEqual(img?.height, 32)
    }
}
