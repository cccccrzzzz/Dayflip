import AppKit
import XCTest
@testable import FlipClock

final class WordFaceTests: XCTestCase {
    private func reading(_ hour: Int, _ minute: Int, use24Hour: Bool = true) -> ClockReading {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let date = Date(timeIntervalSinceReferenceDate: TimeInterval(hour * 3600 + minute * 60))
        return ClockReading(date: date, use24Hour: use24Hour, calendar: utc)
    }

    func testMinutePrecisionAndSpokenForms() {
        for (hour, minute, expected) in [
            (0, 0, "零点整"), (2, 1, "两点零一分"), (9, 10, "九点十分"),
            (10, 15, "十点一刻"), (12, 30, "十二点半"), (14, 45, "十四点三刻"),
            (22, 22, "二十二点二十二分"), (23, 59, "二十三点五十九分")
        ] {
            XCTAssertEqual(ClockWords(reading: reading(hour, minute)).phrase, expected)
        }
    }

    func testOnlyTwelveHourTimeNeedsAPeriod() {
        for (hour, phrase) in [
            (23, "深夜十一点整"), (0, "午夜十二点整"), (1, "凌晨一点整"),
            (12, "中午十二点整"), (14, "下午两点整"), (22, "晚上十点整")
        ] {
            XCTAssertEqual(ClockWords(reading: reading(hour, 0, use24Hour: false)).phrase, phrase)
        }
        XCTAssertEqual(ClockWords(reading: reading(14, 0)).phrase, "十四点整")
    }

    func testDateUsesLocalMonthAndDay() throws {
        let midnight = Date(timeIntervalSinceReferenceDate: 0)
        let west = try XCTUnwrap(TimeZone(secondsFromGMT: -3600))
        XCTAssertEqual(ClockWords(date: midnight, timeZone: .gmt).phrase, "一月一日")
        XCTAssertEqual(ClockWords(date: midnight, timeZone: west).phrase, "十二月三十一日")
    }

    @MainActor
    func testRapidReversalReusesOutlinesAndLeavesOneVisiblePage() async throws {
        _ = NSApplication.shared
        let face = WordFace()
        face.layer.bounds = CGRect(x: 0, y: 0, width: 2000, height: 840)
        let time = reading(23, 59)
        let now = Date(timeIntervalSinceReferenceDate: 0)
        face.update(reading: time, date: nil, scale: 1, animated: false)
        let initial = try XCTUnwrap(face.layer.sublayers?.first)
        for _ in 0..<5 {
            face.update(reading: time, date: now, scale: 1, animated: true)
            face.update(reading: time, date: nil, scale: 1, animated: true)
        }
        face.update(reading: time, date: nil, scale: 2, animated: false)
        let pages = try XCTUnwrap(face.layer.sublayers)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages.filter { $0.opacity == 1 }, [initial])
        for page in pages {
            XCTAssertNil(page.animationKeys())
            XCTAssertNotNil((page as? CAShapeLayer)?.path)
            XCTAssertTrue(face.layer.bounds.contains(page.frame))
            XCTAssertEqual(page.frame.midX, face.layer.bounds.midX, accuracy: 0.1)
            XCTAssertEqual(page.frame.midY, face.layer.bounds.midY, accuracy: 0.1)
            XCTAssertFalse(page.frame.isEmpty)
            XCTAssertEqual(page.contentsScale, 2)
        }
    }
}
