import CoreGraphics
import Vision

/// OCR of a single frame. One string per recognized line, top to bottom then left to right.
public struct TextReader {
    public init() {}

    public func read(_ image: CGImage) async throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Filter so an unsupported language never throws; empty keeps Vision's default.
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        let wanted = ["pt-PT", "en-US"].filter(supported.contains)
        if !wanted.isEmpty { request.recognitionLanguages = wanted }

        // perform() is synchronous: do not call from the main actor.
        try VNImageRequestHandler(cgImage: image).perform([request])

        // Vision boxes are normalized with a bottom-left origin: higher midY is higher on screen.
        // Build rows first (a tolerance comparator is not a strict weak ordering), then sort each by minX.
        var rows: [[VNRecognizedTextObservation]] = []
        for o in (request.results ?? []).sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
            if let first = rows.last?.first,
               abs(first.boundingBox.midY - o.boundingBox.midY)
                   <= 0.5 * min(first.boundingBox.height, o.boundingBox.height) {
                rows[rows.count - 1].append(o)
            } else {
                rows.append([o])
            }
        }
        return rows
            .flatMap { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
            .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
