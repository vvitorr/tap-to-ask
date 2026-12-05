import CoreGraphics
import CoreText
import XCTest
@testable import VACore

final class TextReaderTests: XCTestCase {
    private func render(_ lines: [String]) -> CGImage {
        renderRuns(lines.enumerated().map { ("\($1)", 40, CGFloat($0), 160) }, rows: lines.count)
    }

    /// Black text on white. Each run: text, x, row index (0 = top), font size; shared baseline per row.
    private func renderRuns(_ runs: [(String, CGFloat, CGFloat, CGFloat)], rows: Int) -> CGImage {
        let lines = Array(repeating: "", count: rows)
        let w = 2200, rowH = 300
        let h = rowH * max(lines.count, 1)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for (text, x, row, size) in runs {
            let i = Int(row)
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
            let attrs: [CFString: Any] = [kCTFontAttributeName: font,
                                          kCTForegroundColorAttributeName: CGColor(gray: 0, alpha: 1)]
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary))
            ctx.textPosition = CGPoint(x: x, y: CGFloat(h - (i + 1) * rowH + 90))  // CG origin is bottom-left
            CTLineDraw(line, ctx)
        }
        return ctx.makeImage()!
    }

    func test_reads_rendered_text() async throws {
        let lines = try await TextReader().read(render(["ROUTER 2911"]))
        XCTAssertTrue(lines.contains { $0.contains("2911") }, "got \(lines)")
    }

    func test_reads_two_lines_in_order() async throws {
        let lines = try await TextReader().read(render(["ALPHA 111", "BRAVO 222"]))
        let a = lines.firstIndex { $0.contains("111") }
        let b = lines.firstIndex { $0.contains("222") }
        XCTAssertNotNil(a, "got \(lines)")
        XCTAssertNotNil(b, "got \(lines)")
        if let a, let b { XCTAssertLessThan(a, b) }
    }

    func test_same_row_reads_left_to_right() async throws {
        // Different heights on one baseline: maxY differs, so only row grouping gives left-to-right.
        let img = renderRuns([("LEFT 111", 40, 0, 110), ("RIGHT 222", 1200, 0, 160)], rows: 1)
        let lines = try await TextReader().read(img)
        let a = lines.firstIndex { $0.contains("111") }
        let b = lines.firstIndex { $0.contains("222") }
        XCTAssertNotNil(a, "got \(lines)")
        XCTAssertNotNil(b, "got \(lines)")
        if let a, let b { XCTAssertLessThan(a, b) }
    }

    func test_blank_image_returns_empty() async throws {
        let lines = try await TextReader().read(render([]))
        XCTAssertEqual(lines, [])
    }
}
