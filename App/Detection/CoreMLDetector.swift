import CoreML
import Vision
import VACore

/// Stateless per call (a new request each time), so it is safe to call from any task.
final class CoreMLDetector: Detector, @unchecked Sendable {
    private let model: VNCoreMLModel
    private let minConfidence: Float

    init(minConfidence: Float = 0.4) throws {
        let config = MLModelConfiguration()
        config.computeUnits = .all
        model = try VNCoreMLModel(for: yolo(configuration: config).model)
        self.minConfidence = minConfidence
    }

    func detect(_ frame: CVPixelBuffer) async throws -> [Detection] {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        // Frames are already upright (CameraService rotates them).
        try VNImageRequestHandler(cvPixelBuffer: frame, orientation: .up).perform([request])
        let all = (request.results as? [VNRecognizedObjectObservation] ?? []).compactMap { o -> Detection? in
            guard let top = o.labels.first else { return nil }
            let b = o.boundingBox // Vision: normalized, origin bottom-left
            return Detection(label: top.identifier, confidence: top.confidence,
                             box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height))
        }
        return filtered(all, minConfidence: minConfidence)
    }
}
