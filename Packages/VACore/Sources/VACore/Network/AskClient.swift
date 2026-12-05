import CoreGraphics
import Foundation

public struct AskRequest: @unchecked Sendable {
    public let sessionID: String
    public let question: String
    public let detections: [Track]
    public let selectedIndex: Int?
    public let crop: CGImage
    public let frame: CGImage?
    /// "pt-PT" or "en-US": the language the answer must use (the user's setting, not the history's).
    public let language: String

    public init(sessionID: String, question: String, detections: [Track], selectedIndex: Int? = nil,
                crop: CGImage, frame: CGImage? = nil, language: String = "pt-PT") {
        self.sessionID = sessionID
        self.question = question
        self.detections = detections
        self.selectedIndex = selectedIndex
        self.crop = crop
        self.frame = frame
        self.language = language
    }
}

public enum AskError: Error, Equatable {
    case http(Int)
    case server(String)
    case encodingFailed
    /// Stream closed without the [DONE] marker: the answer may be partial.
    case incomplete
}

public protocol AskClienting: Sendable {
    func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error>
}

public final class AskClient: AskClienting, @unchecked Sendable {
    private let baseURL: URL
    private let session: URLSession
    private let consent: ConsentStore
    private let encode: @Sendable (CGImage) -> Data

    /// `encode` is a test seam; empty output makes `ask` throw `.encodingFailed`.
    public init(baseURL: URL, session: URLSession = .shared, consent: ConsentStore,
                encode: @escaping @Sendable (CGImage) -> Data = { ImageCropper.jpeg($0) }) {
        self.baseURL = baseURL
        self.session = session
        self.consent = consent
        self.encode = encode
    }

    public func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { cont in
            let task = Task {
                do {
                    try consent.requireConsent()  // before anything is built or sent
                    let boundary = "va-\(UUID().uuidString)"
                    var req = URLRequest(url: baseURL.appendingPathComponent("ask"))
                    req.httpMethod = "POST"
                    req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
                    req.httpBody = try Self.body(r, boundary: boundary, encode: encode)
                    let (bytes, resp) = try await session.bytes(for: req)
                    if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        throw AskError.http(http.statusCode)
                    }
                    var sawDone = false
                    for try await line in bytes.lines {  // lines reassembles SSE lines split across chunks
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { sawDone = true; break }
                        guard let obj = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else { continue }
                        if let err = obj["error"] as? String { throw AskError.server(err) }
                        if let delta = obj["delta"] as? String { cont.yield(delta) }
                    }
                    if !sawDone { throw AskError.incomplete }
                    cont.finish()
                } catch {
                    cont.finish(throwing: error)
                }
            }
            cont.onTermination = { _ in task.cancel() }
        }
    }

    static func body(_ r: AskRequest, boundary: String, encode: (CGImage) -> Data) throws -> Data {
        var d = Data()
        func field(_ name: String, _ value: String) {
            d.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        func file(_ name: String, _ image: CGImage) throws {
            let jpg = encode(image)
            if jpg.isEmpty { throw AskError.encodingFailed }
            d.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(name).jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
            d.append(jpg)
            d.append(Data("\r\n".utf8))
        }
        var ctx: [String: Any] = ["detections": r.detections.map {
            ["label": $0.label, "confidence": Double($0.confidence),
             "box": [$0.box.minX, $0.box.minY, $0.box.width, $0.box.height].map { Double($0) }] as [String: Any]
        }]
        if let i = r.selectedIndex { ctx["selected_index"] = i }
        let json = (try? JSONSerialization.data(withJSONObject: ctx)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        field("session_id", r.sessionID)
        field("question", r.question)
        field("context", json)
        field("language", r.language)
        try file("crop", r.crop)
        if let f = r.frame { try file("frame", f) }
        d.append(Data("--\(boundary)--\r\n".utf8))
        return d
    }
}
