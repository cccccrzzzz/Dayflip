import Foundation
import XCTest
@testable import FlipClock

final class MonthCalendarTests: XCTestCase {
    private func shanghai(_ timestamp: String) throws -> MonthCalendar {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: timestamp))
        return MonthCalendar(date, timeZone: zone)
    }

    func testDecemberInShanghai() throws {
        let calendar = try shanghai("2026-12-29T04:00:00Z")
        XCTAssertEqual(calendar.year, 2026)
        XCTAssertEqual(calendar.month, 12)
        XCTAssertEqual(calendar.today, 29)
        XCTAssertEqual(calendar.firstColumn, 2)
        XCTAssertEqual(calendar.dayCount, 31)
        XCTAssertEqual(calendar.rowCount, 5)
        XCTAssertEqual(calendar.column(for: 29), 2)
        XCTAssertEqual(calendar.row(for: 29), 4)
        XCTAssertEqual(calendar.lunarDate, "冬月廿一")
    }

    func testSundayFirstGridHandlesFourAndSixRows() throws {
        let february = try shanghai("2026-02-01T04:00:00Z")
        XCTAssertEqual(february.firstColumn, 0)
        XCTAssertEqual(february.dayCount, 28)
        XCTAssertEqual(february.rowCount, 4)
        XCTAssertEqual(february.row(for: 28), 3)
        XCTAssertEqual(february.column(for: 28), 6)

        let august = try shanghai("2026-08-01T04:00:00Z")
        XCTAssertEqual(august.firstColumn, 6)
        XCTAssertEqual(august.rowCount, 6)
        XCTAssertEqual(august.row(for: 2), 1)
        XCTAssertEqual(august.column(for: 2), 0)
        XCTAssertEqual(august.row(for: 31), 5)
        XCTAssertEqual(august.column(for: 31), 1)
    }

    func testLeapYearAndLocalLunarNewYear() throws {
        let timestamp = "2024-02-09T16:00:00Z"
        let asia = try shanghai(timestamp)
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: timestamp))
        let utc = MonthCalendar(date, timeZone: .gmt)
        XCTAssertEqual(asia.dayCount, 29)
        XCTAssertEqual(asia.column(for: 29), 4)
        XCTAssertEqual(asia.today, 10)
        XCTAssertEqual(asia.lunarDate, "正月初一")
        XCTAssertEqual(utc.today, 9)
        XCTAssertEqual(utc.lunarDate, "腊月三十")
    }

    func testLunarDayNamesAndLeapMonth() throws {
        for (timestamp, label) in [
            ("2024-02-19T04:00:00Z", "正月初十"),
            ("2024-02-29T04:00:00Z", "正月二十"),
            ("2024-03-01T04:00:00Z", "正月廿一"),
            ("2023-03-22T04:00:00Z", "闰二月初一"),
        ] {
            XCTAssertEqual(try shanghai(timestamp).lunarDate, label, timestamp)
        }
    }

    func testHoverDatesAcrossLunarNewYear() throws {
        let calendar = try shanghai("2024-02-01T04:00:00Z")
        XCTAssertEqual(calendar.lunarDate(for: 1), calendar.lunarDate)
        XCTAssertEqual(calendar.lunarDate(for: 9), "腊月三十")
        XCTAssertEqual(calendar.lunarDate(for: 10), "正月初一")
        XCTAssertEqual(calendar.lunarDate(for: 29), "正月二十")
        XCTAssertEqual(calendar.lunarDate(for: 0), "")
        XCTAssertEqual(calendar.lunarDate(for: 30), "")
    }
}
