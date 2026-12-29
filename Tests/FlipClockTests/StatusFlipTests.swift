import AppKit
import XCTest
@testable import FlipClock

final class StatusFlipTests: XCTestCase {
    @MainActor
    func testMovingLeafMasksTheOtherDate() async throws {
        // The old date is opaque on the left, the new date on the right.
        func icon(x: CGFloat) -> NSImage {
            let image = NSImage(size: NSSize(width: 19, height: 16), flipped: false) { _ in
                NSColor.black.setFill()
                NSRect(x: x, y: 0, width: 8, height: 16).fill()
                return true
            }
            image.isTemplate = true
            return image
        }
        let old = icon(x: 0)
        let new = icon(x: 11)
        XCTAssertTrue(StatusFlip.frame(from: old, to: new, progress: 0) === old)
        XCTAssertTrue(StatusFlip.frame(from: old, to: new, progress: 1) === new)

        let pixel = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: pixel))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        for (progress, boundary) in [(1.0 / 3, 12), (0.5, 8), (2.0 / 3, 4)] {
            let frame = StatusFlip.frame(from: old, to: new, progress: progress)
            XCTAssertTrue(frame.isTemplate)
            XCTAssertEqual(frame.size, new.size)
            for y in [1, 5, 10, 14] {
                for x in [3, 15] {
                    context.cgContext.clear(CGRect(x: 0, y: 0, width: 1, height: 1))
                    frame.draw(at: NSPoint(x: -x, y: -y), from: .zero, operation: .sourceOver, fraction: 1)
                    let alpha = try XCTUnwrap(pixel.colorAt(x: 0, y: 0)).alphaComponent
                    XCTAssertEqual(alpha, (y >= boundary) == (x == 15) ? 1 : 0, accuracy: 0.05)
                }
            }
        }
    }
}
