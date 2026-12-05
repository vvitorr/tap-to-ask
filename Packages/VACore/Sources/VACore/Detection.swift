import CoreGraphics
import CoreVideo

public struct Detection: Equatable, Sendable {
    public let label: String
    public let confidence: Float
    /// Normalized 0-1, origin top-left.
    public let box: CGRect

    public init(label: String, confidence: Float, box: CGRect) {
        self.label = label
        self.confidence = confidence
        self.box = box
    }
}

public protocol Detector: Sendable {
    func detect(_ frame: CVPixelBuffer) async throws -> [Detection]
}

public func filtered(_ detections: [Detection], minConfidence: Float) -> [Detection] {
    detections.filter { $0.confidence >= minConfidence }
}
