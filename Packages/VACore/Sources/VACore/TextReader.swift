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

        try VNImageRequestHandler(cgImage: image).perform([request])

        // Vision boxes are normalized with a bottom-left origin: higher maxY is higher on screen.
        return (request.results ?? [])
            .sorted { a, b in
                a.boundingBox.maxY != b.boundingBox.maxY
                    ? a.boundingBox.maxY > b.boundingBox.maxY
                    : a.boundingBox.minX < b.boundingBox.minX
            }
            .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
