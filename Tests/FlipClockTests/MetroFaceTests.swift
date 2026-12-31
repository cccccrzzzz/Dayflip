import AppKit
import XCTest
@testable import FlipClock

@MainActor
final class MetroFaceTests: XCTestCase {
    private func makeFace() throws -> MetroFace {
        _ = NSApplication.shared
        let face = MetroFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.metro.canvasSize))
        return face
    }

    @discardableResult
    private func show(_ face: MetroFace, in zone: String, at instant: String = "2026-12-31T13:41:00Z",
                      preview: Bool = false) throws -> ClockReading {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: instant))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        let reading = ClockReading(date: date, use24Hour: true, calendar: calendar)
        face.update(reading: reading, date: preview ? date : nil, scale: 2, animated: false)
        return reading
    }

    func testDateLineChangesTheDayAndPreviewYearEvenWhenTheClockMatches() async throws {
        let face = try makeFace()
        let west = try show(face, in: "Pacific/Honolulu")
        XCTAssertEqual(face.badgeText, "THUDEC31")
        let east = try show(face, in: "Pacific/Kiritimati")
        XCTAssertEqual(east.accessibilityText, west.accessibilityText)
        XCTAssertEqual(face.badgeText, "FRIJAN01")
        try show(face, in: "Pacific/Kiritimati", preview: true)
        XCTAssertEqual(face.badgeText, "FRI2027")
        try show(face, in: "Pacific/Honolulu", preview: true)
        XCTAssertEqual(face.badgeText, "THU2026")
    }

    func testCaptionRefreshesForBothSameOffsetCitiesAndDaylightSaving() async throws {
        let face = try makeFace()
        let shanghai = try show(face, in: "Asia/Shanghai")
        XCTAssertEqual(face.stationText, "Shanghai–UTC+8")
        XCTAssertFalse(face.splitCaption)
        let singapore = try show(face, in: "Asia/Singapore")
        XCTAssertEqual(singapore.accessibilityText, shanghai.accessibilityText)
        XCTAssertEqual(face.stationText, "Singapore–UTC+8")
        for (instant, offset) in [
            ("2026-03-08T06:59:00Z", "UTC−5"), ("2026-03-08T07:00:00Z", "UTC−4"),
            ("2026-11-01T05:59:00Z", "UTC−4"), ("2026-11-01T06:00:00Z", "UTC−5")
        ] {
            try show(face, in: "America/New_York", at: instant)
            XCTAssertTrue(face.stationText.hasSuffix(offset), instant)
        }
    }

    func testFractionalAndCitylessOffsets() async throws {
        let face = try makeFace()
        try show(face, in: "Asia/Kathmandu")
        XCTAssertTrue(face.stationText.hasSuffix("UTC+5:45"))
        try show(face, in: "America/St_Johns")
        XCTAssertTrue(face.stationText.hasSuffix("UTC−3:30"))
        try show(face, in: "Etc/GMT+3")
        XCTAssertEqual(face.stationText, "UTC−3")
        try show(face, in: "GMT")
        XCTAssertEqual(face.stationText, "UTC")
    }

    func testArrivalCleansUpWithoutAnotherDraw() async throws {
        let face = try makeFace()
        let reading = try show(face, in: "Asia/Shanghai")
        for _ in 0..<3 {
            face.update(reading: reading, date: reading.minuteStart, scale: 2, animated: true)
            face.update(reading: reading, date: nil, scale: 2, animated: true)
        }
        let layers = try XCTUnwrap(face.layer.sublayers)
        let spring = try XCTUnwrap(layers.compactMap { $0.animation(forKey: "arrive") }.first)
        try await Task.sleep(for: .seconds(spring.duration + 0.12))
        XCTAssertTrue(layers.allSatisfy { $0.animation(forKey: "arrive") == nil })
        XCTAssertEqual(face.badgeText, "THUDEC31")
    }

    func testLongStationNamesFitBesideTheDateBullets() async throws {
        let face = try makeFace()
        var sawSplit = false
        for zone in ["America/Argentina/Buenos_Aires", "Antarctica/DumontDUrville", "Pacific/Chatham"] {
            try show(face, in: zone)
            let layers = try XCTUnwrap(face.layer.sublayers)
            let caption = try XCTUnwrap((layers[1] as? CAShapeLayer)?.path).boundingBoxOfPath
            let first = try XCTUnwrap(layers.first { $0.cornerRadius > 0 })
            XCTAssertFalse(caption.isEmpty)
            XCTAssertTrue(face.layer.bounds.contains(caption), zone)
            XCTAssertLessThan(caption.maxX, first.frame.minX, zone)
            sawSplit = sawSplit || face.splitCaption
        }
        XCTAssertTrue(sawSplit)
    }
}
