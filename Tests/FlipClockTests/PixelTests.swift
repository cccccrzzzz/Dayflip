import AppKit
import XCTest
@testable import FlipClock

final class PixelTests: XCTestCase {
    @MainActor
    func testDateReusesOneSheetUntilTimeChanges() async throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let card = FlipCard(style: .pixel)
        card.layer.frame = CGRect(x: 0, y: 0, width: 1800, height: 1800)
        let date = CardValue("31", caption: "DAY")
        func sheet() throws -> CGImage {
            try XCTUnwrap(card.transition?.stack.sublayers?.first?.contents as! CGImage?)
        }
        card.show("41", scale: 2, animated: false)
        XCTAssertEqual((card.layer.contents as! CGImage).width, 96)
        card.prepare(date)
        await card.preparation?.value
        card.show(date, scale: 2, animated: true, upward: false)
        let first = try sheet()
        card.show(date, scale: 2, animated: false, upward: false)
        card.show("41", scale: 2, animated: true, upward: true)
        XCTAssertTrue(try sheet() === first)
        card.show("41", scale: 2, animated: false)
        card.show("42", scale: 2, animated: false)
        card.prepare(date)
        await card.preparation?.value
        card.show(date, scale: 2, animated: true, upward: false)
        XCTAssertFalse(try sheet() === first)
        card.show(date, scale: 2, animated: false, upward: false)
        card.clearSpare()
    }

    func testSingleDigitsAreDistinctAndCentered() throws {
        let side = PixelArtwork.side
        var digits = Set<[UInt8]>()
        for digit in 0...9 {
            let pixels = PixelArtwork.pixels(text: String(digit), period: nil, caption: nil)
            XCTAssertEqual(pixels.count, side * side)
            let columns = pixels.indices.filter { pixels[$0] != 0 }.map { $0 % side }
            let left = try XCTUnwrap(columns.min())
            let right = try XCTUnwrap(columns.max())
            XCTAssertEqual(Double(left + right) / 2, Double(side - 1) / 2, accuracy: 5)
            XCTAssertTrue(digits.insert(pixels).inserted, "Duplicate glyph for \(digit)")
        }
    }

    func testPeriodAndDateLabelsHaveDistinctPixels() {
        let plain = PixelArtwork.pixels(text: "12", period: nil, caption: nil)
        let periods = ["AM", "PM"].map { PixelArtwork.pixels(text: "12", period: $0, caption: nil) }
        let captions = ["MONTH", "DAY"].map { PixelArtwork.pixels(text: "12", period: nil, caption: $0) }
        XCTAssertEqual(Set([plain] + periods + captions).count, 5)
    }

    func testScatterFramesPreserveBothFacesAndShowParticlesAtMidpoint() throws {
        let start = PixelArtwork.pixels(text: "59", period: nil, caption: nil)
        let end = PixelArtwork.pixels(text: "01", period: nil, caption: "DAY")
        let old = try XCTUnwrap(PixelArtwork.image(start))
        let new = try XCTUnwrap(PixelArtwork.image(end))
        let atlas = try XCTUnwrap(PixelScatter.atlas(from: old, to: new))
        let side = PixelArtwork.side
        let count = PixelScatter.frameCount
        XCTAssertEqual(atlas.width, side * count)
        XCTAssertEqual(atlas.height, side)
        XCTAssertEqual(atlas.bitsPerPixel, 8)
        XCTAssertEqual(atlas.bytesPerRow, atlas.width)
        XCTAssertEqual(atlas.colorSpace?.model, .indexed)
        let bytes = Array(try XCTUnwrap(atlas.dataProvider?.data) as Data)
        guard bytes.count >= side * side * count else { return XCTFail("Incomplete pixel atlas") }
        func frame(_ index: Int) -> [UInt8] {
            var result = [UInt8]()
            for row in 0..<side {
                let offset = (row * count + index) * side
                result.append(contentsOf: bytes[offset..<(offset + side)])
            }
            return result
        }
        XCTAssertEqual(frame(0), start)
        XCTAssertEqual(frame(count - 1), end)
        let middle = frame(count / 2)
        XCTAssertTrue(middle.contains { $0 != 0 })
        XCTAssertNotEqual(middle, start)
        XCTAssertNotEqual(middle, end)
    }
}
