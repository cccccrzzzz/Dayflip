import Foundation
import XCTest
@testable import FlipClock

final class ClockReadingTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    // The reference date is midnight UTC on 1 January 2001.
    private func reading(_ minute: Int, use24Hour: Bool = true) -> ClockReading {
        let date = Date(timeIntervalSinceReferenceDate: TimeInterval(minute * 60))
        return ClockReading(date: date, use24Hour: use24Hour, calendar: utc)
    }

    func testHourFormats() {
        XCTAssertEqual(reading(0).accessibilityText, "00:00")
        XCTAssertNil(reading(0).period)
        XCTAssertEqual(reading(9 * 60 + 5).accessibilityText, "09:05")
        XCTAssertEqual(reading(0, use24Hour: false).accessibilityText, "12:00 AM")
        XCTAssertEqual(reading(9 * 60 + 5, use24Hour: false).accessibilityText, "9:05 AM")
        XCTAssertEqual(reading(12 * 60, use24Hour: false).accessibilityText, "12:00 PM")
        XCTAssertEqual(reading(1439, use24Hour: false).accessibilityText, "11:59 PM")
    }

    func testNormalRolloversAnimate() {
        for minute in [600, 720, 780, 1440] {
            for use24Hour in [true, false] {
                let previous = reading(minute - 1, use24Hour: use24Hour)
                XCTAssertTrue(reading(minute, use24Hour: use24Hour).follows(previous))
            }
        }
    }

    func testDiscontinuitiesDoNotAnimate() {
        let previous = reading(35)
        XCTAssertFalse(previous.follows(previous))
        XCTAssertFalse(reading(34).follows(previous))
        XCTAssertFalse(reading(37).follows(previous))
        XCTAssertFalse(reading(1440 + 36).follows(previous))
        XCTAssertFalse(reading(36, use24Hour: false).follows(previous))
    }

    func testDaylightSavingJumpsDoNotAnimate() throws {
        var calendar = utc
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for (instant, before, after) in [
            ("2024-03-10T10:00:00Z", "01:59", "03:00"),
            ("2024-11-03T09:00:00Z", "01:59", "01:00"),
        ] {
            let date = try XCTUnwrap(ISO8601DateFormatter().date(from: instant))
            let previous = ClockReading(
                date: date.addingTimeInterval(-1), use24Hour: true, calendar: calendar
            )
            let current = ClockReading(date: date, use24Hour: true, calendar: calendar)
            XCTAssertEqual(previous.accessibilityText, before)
            XCTAssertEqual(current.accessibilityText, after)
            XCTAssertFalse(current.follows(previous))
        }
    }

    func testNextMinuteIsStrictlyInTheFutureAndAligned() {
        let cases: [(TimeInterval, TimeInterval)] = [
            (-0.25, 0), (0, 60), (59.999, 60), (60, 120), (121.5, 180),
        ]
        for (seconds, expected) in cases {
            let date = Date(timeIntervalSinceReferenceDate: seconds)
            XCTAssertEqual(ClockReading.nextMinute(after: date).timeIntervalSinceReferenceDate, expected)
        }
    }
}
