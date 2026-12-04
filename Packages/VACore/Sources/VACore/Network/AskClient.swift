import CoreGraphics
import Foundation

public struct AskRequest: @unchecked Sendable {
    public let sessionID: String
    public let question: String
    public let detections: [Track]
    public let selectedIndex: Int?
    public let crop: CGImage
    public let frame: CGImage?

    public init(sessionID: String, question: String, detections: [Track], selectedIndex: Int? = nil,
                crop: CGImage, frame: CGImage? = nil) {
        self.sessionID = sessionID
        self.question = question
        self.detections = detections
        self.selectedIndex = selectedIndex
        self.crop = crop
        self.frame = frame
    }
}

public enum AskError: Error, Equatable {
    case http(Int)
    case server(String)
}

public protocol AskClienting: Sendable {
    func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error>
}

public final class AskClient: AskClienting, @unchecked Sendable {
    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    public func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { cont in
            let task = Task {
                do {
                    let boundary = "va-\(UUID().uuidString)"
                    var req = URLRequest(url: baseURL.appendingPathComponent("ask"))
                    req.httpMethod = "POST"
                    req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
                    req.httpBody = Self.body(r, boundary: boundary)
                    let (bytes, resp) = try await session.bytes(for: req)
                    if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        throw AskError.http(http.statusCode)
                    }
                    for try await line in bytes.lines {  // lines reassembles SSE lines split across chunks
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let obj = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else { continue }
                        if let err = obj["error"] as? String { throw AskError.server(err) }
                        if let delta = obj["delta"] as? String { cont.yield(delta) }
                    }
                    cont.finish()
                } catch {
                    cont.finish(throwing: error)
                }
            }
            cont.onTermination = { _ in task.cancel() }
        }
    }

    static func body(_ r: AskRequest, boundary: String) -> Data {
        var d = Data()
        func field(_ name: String, _ value: String) {
            d.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        func file(_ name: String, _ image: CGImage) {
            d.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(name).jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
            d.append(ImageCropper.jpeg(image))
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
        file("crop", r.crop)
        if let f = r.frame { file("frame", f) }
        d.append(Data("--\(boundary)--\r\n".utf8))
        return d
    }
}
