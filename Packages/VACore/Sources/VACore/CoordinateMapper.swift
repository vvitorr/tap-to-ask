import CoreGraphics

/// Maps normalized image boxes to view points for an aspect-fill (cropped) preview.
public struct CoordinateMapper: Sendable {
    private let scale: CGFloat
    private let offset: CGPoint
    private let imageSize: CGSize

    public init(viewSize: CGSize, imageSize: CGSize) {
        // Zero image size would give inf/NaN; every mapping returns .zero instead.
        scale = imageSize.width > 0 && imageSize.height > 0
            ? max(viewSize.width / imageSize.width, viewSize.height / imageSize.height) : 0
        offset = CGPoint(x: (viewSize.width - imageSize.width * scale) / 2,
                         y: (viewSize.height - imageSize.height * scale) / 2)
        self.imageSize = imageSize
    }

    /// Inverse of the mapping: view point to normalized image point (may fall outside 0-1 in the cropped area).
    public func normalizedPoint(for p: CGPoint) -> CGPoint {
        guard scale > 0 else { return .zero }
        return CGPoint(x: (p.x - offset.x) / (imageSize.width * scale),
                       y: (p.y - offset.y) / (imageSize.height * scale))
    }

    public func viewRect(for box: CGRect) -> CGRect {
        guard scale > 0 else { return .zero }
        return CGRect(x: offset.x + box.minX * imageSize.width * scale,
               y: offset.y + box.minY * imageSize.height * scale,
               width: box.width * imageSize.width * scale,
               height: box.height * imageSize.height * scale)
    }
}
