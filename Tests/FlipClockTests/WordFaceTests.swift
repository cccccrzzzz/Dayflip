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
    func testSpaceReversesTheSameInkAndSealMotionWithoutLeavingMasks() async throws {
        _ = NSApplication.shared
        let face = WordFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.word.canvasSize))
        let time = reading(9, 41)
        let date = Date(timeIntervalSinceReferenceDate: 0)
        face.update(reading: time, date: nil, scale: 2, animated: false)
        let clock = try XCTUnwrap(face.layer.sublayers?.first)
        let start = CACurrentMediaTime()
        face.update(reading: time, date: date, scale: 2, animated: true, at: start, frameRate: .default)
        let timeline = try XCTUnwrap(face.transition)
        let parts = try XCTUnwrap(timeline.stack.sublayers)
        let seals = parts.compactMap { $0 as? CAShapeLayer }.filter { $0.fillRule == .evenOdd }
        XCTAssertEqual(seals.count, 2)
        for seal in seals {
            let tracks = (seal.animationKeys() ?? []).compactMap { seal.animation(forKey: $0) as? CAPropertyAnimation }
            XCTAssertTrue(tracks.contains { $0.keyPath == "transform.scale" })
        }
        XCTAssertFalse(timeline.returning)
        XCTAssertTrue(parts.contains { $0.mask != nil })

        var instant = start + timeline.duration * 0.65
        for index in 0..<15 {
            let release = index.isMultiple(of: 2)
            let before = timeline.position(at: instant)
            XCTAssertGreaterThan(before, 0)
            XCTAssertLessThan(before, timeline.duration)
            face.update(reading: time, date: release ? nil : date, scale: 2, animated: true,
                        at: instant, frameRate: .default)
            XCTAssertTrue(face.transition === timeline)
            XCTAssertEqual(timeline.returning, release)
            XCTAssertEqual(timeline.position(at: instant), before, accuracy: 0.0001)
            XCTAssertEqual(timeline.stack.sublayers, parts)
            instant += timeline.duration * 0.30
        }

        face.update(reading: time, date: nil, scale: 2, animated: false)
        XCTAssertNil(face.transition)
        XCTAssertNil(timeline.stack.superlayer)
        let pages = try XCTUnwrap(face.layer.sublayers)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages.filter { $0.opacity == 1 }, [clock])
        for shape in pages.flatMap({ $0.sublayers ?? [] }) {
            XCTAssertNil(shape.mask)
            XCTAssertNil(shape.animationKeys())
        }
    }

    @MainActor
    func testMidnightDateChangeIsNotTreatedAsAReversedSpacePress() async throws {
        _ = NSApplication.shared
        let face = WordFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.word.canvasSize))
        let midnight = Calendar(identifier: .gregorian).startOfDay(for: Date())
        let now = CACurrentMediaTime()
        let previous = midnight.addingTimeInterval(-60)
        face.update(reading: reading(23, 59), date: previous, scale: 1, animated: false)
        face.update(reading: reading(0, 0), date: midnight, scale: 1, animated: true,
                    at: now, frameRate: .default)
        let change = try XCTUnwrap(face.transition)
        let release = now + change.duration / 2
        face.update(reading: reading(0, 0), date: nil, scale: 1, animated: true,
                    at: release, frameRate: .default)
        let back = try XCTUnwrap(face.transition)
        XCTAssertTrue(back.returning)
        XCTAssertNil(change.stack.superlayer)
        XCTAssertEqual(back.position(at: release), back.duration, accuracy: 0.0001)
    }

    @MainActor
    func testMinuteTickOnlyReplacesTheChangedCharacterAndLeavesTheSealStill() async throws {
        _ = NSApplication.shared
        let face = WordFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.word.canvasSize))
        face.update(reading: reading(9, 41), date: nil, scale: 1, animated: false)
        face.update(reading: reading(9, 42), date: nil, scale: 1, animated: true,
                    at: CACurrentMediaTime(), frameRate: .default)
        let parts = try XCTUnwrap(face.transition?.stack.sublayers)
        // Only 一 leaves and 二 arrives. The other characters share their positions.
        XCTAssertEqual(parts.filter { $0.mask != nil }.count, 2)
        let seals = parts.compactMap { $0 as? CAShapeLayer }.filter { $0.fillRule == .evenOdd }
        XCTAssertEqual(seals.count, 1)
        let seal = try XCTUnwrap(seals.first)
        XCTAssertNil(seal.mask)
        XCTAssertNil(seal.animationKeys())
        face.update(reading: reading(9, 42), date: nil, scale: 1, animated: false)
        XCTAssertNil(face.transition)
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
