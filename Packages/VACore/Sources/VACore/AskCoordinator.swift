import CoreGraphics
import Foundation

/// Builds an `AskRequest` from the current detections and forwards it to the client.
/// Holds only the conversation id; frames and tracks are passed per call, so nothing is retained.
public final class AskCoordinator: @unchecked Sendable {
    private let client: AskClienting
    private let lock = NSLock()
    private var _sessionID = UUID().uuidString

    public init(client: AskClienting) { self.client = client }

    /// Stable until `newConversation()`.
    public var sessionID: String { lock.withLock { _sessionID } }

    public func newConversation() { lock.withLock { _sessionID = UUID().uuidString } }

    /// `selected` nil -> the whole frame is the crop. Note: during the SelectionTracker grace gap the
    /// selected track is briefly nil, so a question asked then goes to the full frame.
    /// Client errors (including consent and server errors) surface through the returned stream only.
    public func ask(question: String, selected: Track?, tracks: [Track], frame: CGImage) -> AsyncThrowingStream<String, Error> {
        let req: AskRequest
        if let selected {
            req = AskRequest(sessionID: sessionID, question: question, detections: tracks,
                             selectedIndex: tracks.firstIndex(where: { $0.id == selected.id }),
                             crop: ImageCropper.crop(frame, to: selected.box),
                             frame: ImageCropper.crop(frame, to: CGRect(x: 0, y: 0, width: 1, height: 1), maxSide: 1024))
        } else {
            req = AskRequest(sessionID: sessionID, question: question, detections: tracks, crop: ImageCropper.crop(frame, to: CGRect(x: 0, y: 0, width: 1, height: 1)))
        }
        return client.ask(req)
    }
}
