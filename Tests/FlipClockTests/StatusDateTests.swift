import AppKit
import XCTest
@testable import FlipClock

final class StatusDateTests: XCTestCase {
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
