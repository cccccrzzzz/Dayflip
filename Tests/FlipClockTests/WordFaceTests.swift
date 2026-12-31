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

    func testTwelveHourPeriodsAndTraditionalDoubleHourBoundary() {
        for (hour, heading, phrase, seal) in [
            (23, "深夜", "十一点整", "子时"), (0, "午夜", "十二点整", "子时"),
            (1, "凌晨", "一点整", "丑时"), (12, "中午", "十二点整", "午时"),
            (14, "下午", "两点整", "未时"), (22, "晚上", "十点整", "亥时")
        ] {
            let words = ClockWords(reading: reading(hour, 0, use24Hour: false))
            XCTAssertEqual(words.heading, heading)
            XCTAssertEqual(words.phrase, phrase)
            XCTAssertEqual(words.seal, seal)
            XCTAssertEqual(ClockWords(reading: reading(hour, 0)).seal, seal)
        }
    }

    func testDateUsesLocalDayForAllThreeLines() throws {
        let midnight = Date(timeIntervalSinceReferenceDate: 0)
        let east = ClockWords(date: midnight, timeZone: .gmt)
        XCTAssertEqual(east.heading, "二〇〇一年")
        XCTAssertEqual(east.phrase, "一月一日")
        XCTAssertEqual(east.seal, "周一")
        let west = ClockWords(date: midnight, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: -3600)))
        XCTAssertEqual(west.heading, "二〇〇〇年")
        XCTAssertEqual(west.phrase, "十二月三十一日")
        XCTAssertEqual(west.seal, "周日")
    }

    @MainActor
    func testRapidReversalReusesOutlinesAndLeavesOneVisiblePage() async throws {
        _ = NSApplication.shared
        let face = WordFace()
        face.layer.bounds = CGRect(x: 0, y: 0, width: 2000, height: 840)
        let time = reading(23, 59)
        let now = Date(timeIntervalSinceReferenceDate: 0)
        face.update(reading: time, date: nil, now: now, scale: 1, animated: false)
        let initial = try XCTUnwrap(face.layer.sublayers?.first)
        for _ in 0..<5 {
            face.update(reading: time, date: now, now: now, scale: 1, animated: true)
            face.update(reading: time, date: nil, now: now, scale: 1, animated: true)
        }
        face.update(reading: time, date: nil, now: now, scale: 2, animated: false)
        let pages = try XCTUnwrap(face.layer.sublayers)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages.filter { $0.opacity == 1 }, [initial])
        for page in pages {
            XCTAssertNil(page.animationKeys())
            let shapes = try XCTUnwrap(page.sublayers)
            XCTAssertEqual(shapes.count, 3)
            for shape in shapes {
                XCTAssertTrue(face.layer.bounds.contains(shape.frame))
                XCTAssertFalse(shape.frame.isEmpty)
                XCTAssertEqual(shape.contentsScale, 2)
            }
        }
    }
}
