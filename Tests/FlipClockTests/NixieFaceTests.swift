import AppKit
import XCTest
@testable import FlipClock

@MainActor
final class NixieFaceTests: XCTestCase {
    func testManualDatePreparationIsSharedAcrossScreens() async throws {
        _ = NSApplication.shared
        let faces = [ClockView(frame: CGRect(x: 0, y: 0, width: 920, height: 640)),
                     ClockView(frame: CGRect(x: 0, y: 0, width: 1440, height: 900))]
        let date = try XCTUnwrap(Calendar(identifier: .gregorian).date(
            from: DateComponents(year: 2026, month: 12, day: 29, hour: 8, minute: 35)
        ))
        let reading = ClockReading(date: date, use24Hour: true)
        for clock in faces {
            clock.style = .nixie
            clock.display(reading, animate: false)
            clock.display(reading, animate: false, prepareDate: date)
        }
        let job = try XCTUnwrap(faces[0].preparations.first)
        XCTAssertEqual(faces[1].preparations.first, job)
        await job.value
        for clock in faces {
            clock.display(reading, animate: true, previewDate: date, prepareDate: date)
            clock.display(reading, animate: true, prepareDate: date)
            XCTAssertTrue(clock.preparations.isEmpty)
        }
    }

    func testDisplaysShareWireImagesAndOnlyChangedDigitsLightUp() async throws {
        _ = NSApplication.shared
        let date = try XCTUnwrap(Calendar(identifier: .gregorian).date(
            from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 41)
        ))
        let face = NixieFace()
        let other = NixieFace()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        func show(_ dial: NixieFace, minute: Int = 0, preview: Bool = false) {
            let now = date.addingTimeInterval(TimeInterval(minute * 60))
            dial.update(reading: ClockReading(date: now, use24Hour: true), date: preview ? date : nil,
                        scale: 2, animated: minute != 0)
        }
        show(face)
        show(other)
        let parts = try XCTUnwrap(face.layer.sublayers)
        let otherParts = try XCTUnwrap(other.layer.sublayers)
        XCTAssertEqual(parts.count, 5)
        XCTAssertTrue(parts.allSatisfy { $0.sublayers == nil && $0.contents != nil })
        XCTAssertTrue(zip(parts, otherParts).allSatisfy { $0.contents as AnyObject? === $1.contents as AnyObject? })
        let digits = parts.prefix(4)
        let initial = try digits.map { try XCTUnwrap($0.contents as AnyObject?) }
        let colon = try XCTUnwrap(parts.last?.contents as AnyObject?)

        show(face, minute: 1)
        XCTAssertEqual(digits.indices.filter { digits[$0].contents as AnyObject? !== initial[$0] }, [3])
        XCTAssertEqual(digits.indices.filter { digits[$0].animation(forKey: "strike") != nil }, [3])
        let strike = try XCTUnwrap(digits[3].animation(forKey: "strike") as? CABasicAnimation)
        XCTAssertEqual(strike.toValue as? Double, 1)
        show(face, preview: true)
        XCTAssertFalse(parts.last?.contents as AnyObject? === colon)
        show(face)
        XCTAssertTrue(parts.last?.contents as AnyObject? === colon)
        XCTAssertTrue(zip(initial, digits).allSatisfy { $0 === $1.contents as AnyObject? })
    }
}
