import AppKit
import XCTest
@testable import FlipClock

final class BraunFaceTests: XCTestCase {
    @MainActor
    func testHandsKeepTimeAcrossFormatAndDateChanges() async throws {
        _ = NSApplication.shared
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let date = Date(timeIntervalSinceReferenceDate: 15 * 3600 + 30 * 60 + 45.75)
        let face = BraunFace()
        face.layer.bounds = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        func show(_ use24Hour: Bool, preview: Bool) {
            face.update(reading: ClockReading(date: date, use24Hour: use24Hour, calendar: utc),
                        date: preview ? date : nil, now: date, scale: 1, animated: false)
        }

        show(true, preview: false)
        let hands = (face.layer.sublayers ?? []).flatMap { $0.sublayers ?? [] }
            .filter { $0.anchorPoint.y < 0.5 }
        XCTAssertEqual(hands.count, 3)
        guard hands.count == 3 else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for format in [true, false] {
            show(format, preview: false)
            XCTAssertEqual(hands[0].superlayer?.opacity, 1)
            XCTAssertEqual(hands[0].affineTransform().a, cos(7 * CGFloat.pi / 12), accuracy: 1e-6)
            XCTAssertEqual(hands[0].affineTransform().b, -sin(7 * CGFloat.pi / 12), accuracy: 1e-6)
            XCTAssertEqual(hands[1].affineTransform().a, -1, accuracy: 1e-6)
            XCTAssertEqual(hands[2].isHidden, reduced)
            if !reduced {
                XCTAssertEqual(hands[2].affineTransform().b, 1, accuracy: 1e-6)
                let tick = try XCTUnwrap(hands[2].animation(forKey: "tick") as? CAKeyframeAnimation)
                XCTAssertEqual(tick.calculationMode, .discrete)
                XCTAssertEqual(tick.duration, 60)
                XCTAssertEqual(tick.keyTimes?.count, 61)
            }
            show(format, preview: true)
            XCTAssertEqual(hands[0].superlayer?.opacity, 0)
            XCTAssertNil(hands[2].animation(forKey: "tick"))
        }
    }
}
