import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox

public enum ImageCropper {
    /// `normalized`: 0-1, origin top-left (same as `Track.box`). Clamped to the image;
    /// an empty result after clamping falls back to the full image. Output max side <= maxSide.
    public static func crop(_ image: CGImage, to normalized: CGRect, maxSide: Int = 768) -> CGImage {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let px = CGRect(x: normalized.minX * w, y: normalized.minY * h,
                        width: normalized.width * w, height: normalized.height * h)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
        let cropped = (px.isNull || px.width < 1 || px.height < 1) ? image : (image.cropping(to: px) ?? image)
        let longest = max(cropped.width, cropped.height)
        guard longest > maxSide else { return cropped }
        let s = CGFloat(maxSide) / CGFloat(longest)
        let nw = max(1, Int((CGFloat(cropped.width) * s).rounded())), nh = max(1, Int((CGFloat(cropped.height) * s).rounded()))
        guard let ctx = CGContext(data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return cropped }
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return ctx.makeImage() ?? cropped
    }

    public static func jpeg(_ image: CGImage, quality: CGFloat = 0.7) -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : Data()
    }

    /// Copies a camera buffer into a standalone CGImage (so the buffer pool can recycle); nil if unsupported.
    public static func cgImage(from buffer: CVPixelBuffer) -> CGImage? {
        var out: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &out)
        return out
    }
}
