import AppKit
import XCTest
@testable import FlipClock

final class StatusDateTests: XCTestCase {
    func testDetailsUseISOWeekYearAcrossNewYear() throws {
        for (timestamp, expected) in [
            ("2026-12-29T12:00:00Z", "12月29日 · 星期二 · 2026 年第 53 周"),
            ("2021-01-01T00:00:00Z", "1月1日 · 星期五 · 2020 年第 53 周"),
            ("2018-12-31T00:00:00Z", "12月31日 · 星期一 · 2019 年第 1 周"),
        ] {
            let date = try instant(timestamp)
            XCTAssertEqual(StatusDate.details(for: date, timeZone: .gmt), expected)
        }
    }

    func testCopyTextAndMonthDayUseLocalCalendarDate() throws {
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let date = try instant("2020-12-31T16:00:00Z")
        XCTAssertEqual(StatusDate.copyText(for: date, timeZone: .gmt), "2020-12-31")
        XCTAssertEqual(StatusDate.copyText(for: date, timeZone: shanghai), "2021-01-01")
        let parts = StatusDate.monthDay(for: date, timeZone: shanghai)
        XCTAssertEqual(parts.month, "01")
        XCTAssertEqual(parts.day, "01")
        let leapDay = try instant("2024-02-29T12:00:00Z")
        XCTAssertEqual(StatusDate.copyText(for: leapDay, timeZone: .gmt), "2024-02-29")
    }

    func testNightStartsAt22AndEndsAt7LocalTime() throws {
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        for (timestamp, expected) in [
            ("2026-12-29T13:59:59Z", false),
            ("2026-12-29T14:00:00Z", true),
            ("2026-12-29T16:00:00Z", true),
            ("2026-12-29T22:59:59Z", true),
            ("2026-12-29T23:00:00Z", false),
        ] {
            let date = try instant(timestamp)
            XCTAssertEqual(StatusDate.isNight(at: date, timeZone: shanghai), expected, timestamp)
        }
    }

    @MainActor
    func testEveryDayHasADistinctFlipIcon() async throws {
        _ = NSApplication.shared
        var images = Set<Data>()
        for day in 1...31 {
            let image = StatusIcon.make(dayNumber: String(day))
            XCTAssertTrue(image.isTemplate)
            XCTAssertEqual(image.size, CGSize(width: 19, height: 16))
            let bitmap = try XCTUnwrap(image.tiffRepresentation)
            XCTAssertTrue(images.insert(bitmap).inserted, "Duplicate icon for day \(day)")
        }
    }

    func testDayNumber() throws {
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let date = try instant("2026-03-04T16:15:00Z")
        XCTAssertEqual(StatusDate.dayNumber(for: date, timeZone: .gmt), "4")
        XCTAssertEqual(StatusDate.dayNumber(for: date, timeZone: shanghai), "5")
        let december = try instant("2026-12-29T00:00:00Z")
        XCTAssertEqual(StatusDate.dayNumber(for: december, timeZone: shanghai), "29")
    }

    private func instant(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }

    func testNewYearAtMidnight() throws {
        let before = try instant("2026-12-31T23:59:59Z")
        let midnight = try instant("2027-01-01T00:00:00Z")
        XCTAssertEqual(StatusDate.title(for: before, timeZone: .gmt), "12月31日")
        XCTAssertEqual(StatusDate.nextUpdate(after: before, timeZone: .gmt), midnight)
        XCTAssertEqual(StatusDate.title(for: midnight, timeZone: .gmt), "1月1日")
    }

    func testLocalDateWithoutZeroPadding() throws {
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let date = try instant("2026-03-04T16:15:00Z")
        XCTAssertEqual(StatusDate.title(for: date, timeZone: .gmt), "3月4日")
        XCTAssertEqual(StatusDate.title(for: date, timeZone: shanghai), "3月5日")
    }

    func testSpringForwardDayEndsAfter23Hours() throws {
        let losAngeles = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let start = try instant("2024-03-10T08:00:00Z")
        let next = StatusDate.nextUpdate(after: start, timeZone: losAngeles)
        XCTAssertEqual(next.timeIntervalSince(start), 23 * 3600)
        XCTAssertEqual(StatusDate.title(for: next, timeZone: losAngeles), "3月11日")
    }
}
