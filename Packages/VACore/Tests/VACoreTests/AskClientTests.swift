import CoreGraphics
import XCTest
@testable import VACore

final class FakeProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var chunks: [String] = []
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var failure: Error?
    nonisolated(unsafe) static var requestCount = 0
    nonisolated(unsafe) static var lastBody = Data()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requestCount += 1
        if let f = Self.failure { client?.urlProtocol(self, didFailWithError: f); return }
        if let s = request.httpBodyStream {
            s.open(); var buf = [UInt8](repeating: 0, count: 65536); var d = Data()
            while s.hasBytesAvailable { let n = s.read(&buf, maxLength: buf.count); if n <= 0 { break }; d.append(buf, count: n) }
            Self.lastBody = d
        } else { Self.lastBody = request.httpBody ?? Data() }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil,
                                                              headerFields: ["Content-Type": "text/event-stream"])!, cacheStoragePolicy: .notAllowed)
        for c in Self.chunks { client?.urlProtocol(self, didLoad: Data(c.utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class AskClientTests: XCTestCase {
    private func client(consent: Bool = true, encode: (@Sendable (CGImage) -> Data)? = nil) -> AskClient {
        let store = ConsentStore(defaults: UserDefaults(suiteName: "t.\(UUID().uuidString)")!)
        if consent { store.grant() }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [FakeProtocol.self]
        FakeProtocol.chunks = []; FakeProtocol.status = 200; FakeProtocol.failure = nil; FakeProtocol.requestCount = 0
        let url = URL(string: "http://test.local")!, sess = URLSession(configuration: cfg)
        return encode.map { AskClient(baseURL: url, session: sess, consent: store, encode: $0) }
            ?? AskClient(baseURL: url, session: sess, consent: store)
    }
    private func request() -> AskRequest {
        let img = ImageTestSupport.solid(10, 10)
        return AskRequest(sessionID: "s", question: "q?",
                          detections: [Track(id: 1, label: "cup", confidence: 0.9, box: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4))],
                          selectedIndex: 0, crop: img, frame: img)
    }
    private func collect(_ s: AsyncThrowingStream<String, Error>) async throws -> [String] {
        var out: [String] = []; for try await d in s { out.append(d) }; return out
    }

    func test_parses_sse_deltas_in_order() async throws {
        let c = client()
        // second line split across chunks, plus blank and non-data lines
        FakeProtocol.chunks = ["data: {\"delta\":\"Ol\"}\n\n: ping\n\ndata: {\"del", "ta\":\"á\"}\n\n", "data: [DONE]\n\n"]
        let got = try await collect(c.ask(request()))
        XCTAssertEqual(got, ["Ol", "á"])
        let body = String(decoding: FakeProtocol.lastBody, as: UTF8.self)
        for k in ["name=\"session_id\"", "name=\"question\"", "name=\"context\"", "name=\"crop\"", "name=\"frame\"",
                  "\"selected_index\":0", "\"label\":\"cup\""] { XCTAssertTrue(body.contains(k), k) }
    }

    func test_stops_on_DONE() async throws {
        let c = client()
        FakeProtocol.chunks = ["data: {\"delta\":\"a\"}\n\ndata: [DONE]\n\ndata: {\"delta\":\"b\"}\n\n"]
        let got = try await collect(c.ask(request()))
        XCTAssertEqual(got, ["a"])
    }

    func test_stream_closed_without_DONE_throws_incomplete() async {
        let c = client()
        FakeProtocol.chunks = ["data: {\"delta\":\"a\"}\n\n"]
        var got: [String] = []
        do { for try await d in c.ask(request()) { got.append(d) }; XCTFail() } catch { XCTAssertEqual(error as? AskError, .incomplete) }
        XCTAssertEqual(got, ["a"])
    }

    func test_error_event_is_thrown() async {
        let c = client()
        FakeProtocol.chunks = ["data: {\"delta\":\"a\"}\n\ndata: {\"error\":\"falhou\"}\n\ndata: [DONE]\n\n"]
        do { _ = try await collect(c.ask(request())); XCTFail() } catch { XCTAssertEqual(error as? AskError, .server("falhou")) }
    }

    func test_non_2xx_is_thrown_with_status() async {
        let c = client(); FakeProtocol.status = 413
        do { _ = try await collect(c.ask(request())); XCTFail() } catch { XCTAssertEqual(error as? AskError, .http(413)) }
    }

    func test_connection_error_is_thrown_not_swallowed() async {
        let c = client(); FakeProtocol.failure = URLError(.cannotConnectToHost)
        do { _ = try await collect(c.ask(request())); XCTFail() } catch { XCTAssertEqual((error as? URLError)?.code, .cannotConnectToHost) }
    }

    func test_ask_without_consent_throws_and_sends_nothing() async {
        let c = client(consent: false)
        FakeProtocol.chunks = ["data: {\"delta\":\"a\"}\n\n"]
        do { _ = try await collect(c.ask(request())); XCTFail() } catch { XCTAssertEqual(error as? ConsentError, .notGranted) }
        XCTAssertEqual(FakeProtocol.requestCount, 0)
    }

    func test_empty_jpeg_throws_before_sending() async {
        let c = client(encode: { _ in Data() })  // seam: encoder that fails
        do { _ = try await collect(c.ask(request())); XCTFail() } catch { XCTAssertEqual(error as? AskError, .encodingFailed) }
        XCTAssertEqual(FakeProtocol.requestCount, 0)
    }
}
