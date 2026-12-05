import CoreGraphics
import XCTest
@testable import VACore

enum ImageTestSupport {
    /// Noisy image so JPEG size is realistic (worst case).
    static func solid(_ w: Int, _ h: Int, noisy: Bool = false) -> CGImage {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        if noisy {
            var g = SystemRandomNumberGenerator()
            for _ in 0..<4000 {
                ctx.setFillColor(CGColor(red: .random(in: 0...1, using: &g), green: .random(in: 0...1, using: &g), blue: .random(in: 0...1, using: &g), alpha: 1))
                ctx.fill(CGRect(x: Int.random(in: 0..<w, using: &g), y: Int.random(in: 0..<h, using: &g), width: 20, height: 20))
            }
        }
        return ctx.makeImage()!
    }
}

final class ImageCropperTests: XCTestCase {
    func test_crop_clamps_box_outside_image() {
        let img = ImageTestSupport.solid(100, 200)
        let c = ImageCropper.crop(img, to: CGRect(x: 0.5, y: 0.5, width: 1, height: 1))
        XCTAssertEqual(c.width, 50); XCTAssertEqual(c.height, 100)
    }

    func test_crop_fully_outside_or_degenerate_returns_full_image() {
        let img = ImageTestSupport.solid(100, 200)
        for r in [CGRect(x: 2, y: 2, width: 0.1, height: 0.1), CGRect(x: 0.5, y: 0.5, width: 0, height: 0)] {
            let c = ImageCropper.crop(img, to: r)
            XCTAssertEqual(c.width, 100); XCTAssertEqual(c.height, 200)
        }
    }

    func test_crop_downscales_to_maxSide() {
        let img = ImageTestSupport.solid(3000, 1500)
        let c = ImageCropper.crop(img, to: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertEqual(c.width, 768); XCTAssertEqual(c.height, 384)
    }

    func test_crop_uses_top_left_origin() {
        let ctx = CGContext(data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 5, width: 10, height: 5)) // CG bottom-left: y 5..10 is the TOP half
        let top = ImageCropper.crop(ctx.makeImage()!, to: CGRect(x: 0, y: 0, width: 1, height: 0.5))
        let data = top.dataProvider!.data! as Data
        XCTAssertGreaterThan(data[0], 200); XCTAssertLessThan(data[1], 100) // red, not the black bottom half
    }

    func test_jpeg_768_is_well_under_1MB() {
        let c = ImageCropper.crop(ImageTestSupport.solid(2000, 2000, noisy: true), to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let d = ImageCropper.jpeg(c)
        XCTAssertEqual(Array(d.prefix(2)), [0xFF, 0xD8])
        XCTAssertLessThan(d.count, 1_000_000)
    }
}
