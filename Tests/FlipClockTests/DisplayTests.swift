import AppKit
import XCTest
@testable import FlipClock

final class DisplayTests: XCTestCase {
    func testNumeralBoundsAndCounters() {
        for value in 0..<60 {
            let path = DialDigits.path(for: String(format: "%02d", value))
            let box = path.boundingBoxOfPath
            XCTAssertGreaterThanOrEqual(box.minX, 55)
            XCTAssertLessThanOrEqual(box.maxX, 945)
            XCTAssertEqual(box.midY, 500, accuracy: 5)
            XCTAssertGreaterThanOrEqual(box.height, 740)
        }
        let zero = DialDigits.path(for: "0")
        XCTAssertFalse(zero.contains(CGPoint(x: 500, y: 500), using: .evenOdd))
        XCTAssertTrue(zero.contains(CGPoint(x: 350, y: 500), using: .evenOdd))
    }

    @MainActor
    func testLayoutFitsAndKeepsHingeOnPixelGrid() async {
        for size in [CGSize(width: 320, height: 180), CGSize(width: 1512, height: 982),
                     CGSize(width: 673, height: 1011), CGSize(width: 3440, height: 1001)] {
            for scale: CGFloat in [1, 2] {
                for zoom in ClockView.zoomRange {
                    let layout = ClockLayout(size: size, scale: scale, zoom: zoom)
                    let bounds = CGRect(origin: .zero, size: size)
                    XCTAssertTrue(bounds.contains(layout.left))
                    XCTAssertTrue(bounds.contains(layout.right))
                    XCTAssertEqual(layout.left.size, layout.right.size)
                    XCTAssertLessThan(layout.left.maxX, layout.right.minX)
                    XCTAssertEqual(layout.left.midY, layout.right.midY)
                    XCTAssertEqual(layout.left.midY * scale, (layout.left.midY * scale).rounded())
                    XCTAssertEqual(layout.left.minX + layout.right.maxX, size.width, accuracy: 1 / scale)
                }
            }
        }
    }

    @MainActor
    func testChangingDigitsUsesTemporaryLeavesAndCanBeInterrupted() async throws {
        let card = FlipCard()
        card.layer.frame = CGRect(x: 0, y: 0, width: 250, height: 250)
        card.show("59", scale: 2, animated: false)
        XCTAssertNotNil(card.layer.contents)
        card.show("59", scale: 2, animated: true)
        XCTAssertNil(card.layer.sublayers?.first)
        card.show("00", scale: 2, animated: true)
        let stack = try XCTUnwrap(card.layer.sublayers?.first)
        let leaves = try XCTUnwrap(stack.sublayers)
        XCTAssertEqual(leaves.count, 3)
        XCTAssertEqual(leaves[1].frame.minY, 125, accuracy: 0.001)
        XCTAssertEqual(leaves[2].frame.maxY, 125)
        XCTAssertNotNil(leaves[1].animation(forKey: "flip"))
        XCTAssertNotNil(leaves[2].animation(forKey: "flip"))
        card.show("52", scale: 2, animated: false)
        XCTAssertNil(card.layer.sublayers?.first)
    }

    @MainActor
    func testClockRendersBothFormats() async throws {
        _ = NSApplication.shared
        let size = CGSize(width: 1440, height: 900)
        let clock = ClockView(frame: CGRect(origin: .zero, size: size))
        let layer = try XCTUnwrap(clock.layer)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        for (hour, minute, use24) in [
            (9, 41, true), (21, 8, false), (12, 0, false), (23, 59, true),
            (9, 0, false), (16, 27, true), (11, 11, false), (20, 48, true),
        ] {
            let date = Date(timeIntervalSinceReferenceDate: TimeInterval((hour * 60 + minute) * 60))
            let reading = ClockReading(date: date, use24Hour: use24, calendar: calendar)
            clock.display(reading, animate: false)
            let cards = try XCTUnwrap(layer.sublayers)
            XCTAssertEqual(cards.count, 2)
            XCTAssertTrue(cards.allSatisfy { $0.contents != nil })
            XCTAssertEqual(clock.accessibilityValue() as? String, reading.accessibilityText)

            try savePreview(layer, as: "\(hour)-\(minute)")
        }
    }
}

@MainActor
func savePreview(_ layer: CALayer, as name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["FLIPCLOCK_PREVIEWS"] else { return }
    let directory = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let context = try XCTUnwrap(CGContext(
        data: nil, width: Int(layer.bounds.width), height: Int(layer.bounds.height),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    layer.render(in: context)
    let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(context.makeImage()))
    let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    try png.write(to: directory.appendingPathComponent("\(name).png"))
}
