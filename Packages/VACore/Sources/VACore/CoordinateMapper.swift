import CoreGraphics

/// Maps normalized image boxes to view points for an aspect-fill (cropped) preview.
public struct CoordinateMapper: Sendable {
    private let scale: CGFloat
    private let offset: CGPoint
    private let imageSize: CGSize

    public init(viewSize: CGSize, imageSize: CGSize) {
        scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        offset = CGPoint(x: (viewSize.width - imageSize.width * scale) / 2,
                         y: (viewSize.height - imageSize.height * scale) / 2)
        self.imageSize = imageSize
    }

    public func viewRect(for box: CGRect) -> CGRect {
        CGRect(x: offset.x + box.minX * imageSize.width * scale,
               y: offset.y + box.minY * imageSize.height * scale,
               width: box.width * imageSize.width * scale,
               height: box.height * imageSize.height * scale)
    }
}
