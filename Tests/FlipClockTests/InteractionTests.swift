import AppKit
import XCTest
@testable import FlipClock

final class InteractionTests: XCTestCase {
    @MainActor
    func testOnlyPlainOptionLeftClickCopies() async throws {
        _ = NSApplication.shared
        for (type, flags, copy): (NSEvent.EventType, NSEvent.ModifierFlags, Bool) in [
            (.leftMouseDown, .option, true), (.leftMouseDown, [.option, .capsLock], true),
            (.leftMouseDown, [], false), (.rightMouseDown, .option, false),
            (.leftMouseDown, [.option, .control], false), (.leftMouseDown, [.option, .command], false),
        ] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ))
            XCTAssertEqual(DayButton.isCopyClick(event), copy)
        }
    }

    @MainActor
    func testMidnightAnimationSkipsLateWakeUpsAndResyncs() async {
        let midnight = Date(timeIntervalSinceReferenceDate: 0)
        func shouldAnimate(_ delta: TimeInterval, previous: String? = "31", due: Date?) -> Bool {
            DayButton.crossedMidnight(at: midnight.addingTimeInterval(delta),
                                      scheduled: due, previousDay: previous, timeZone: .gmt)
        }
        XCTAssertTrue(shouldAnimate(0.1, due: midnight))
        XCTAssertFalse(shouldAnimate(0, due: nil))
        XCTAssertFalse(shouldAnimate(0, previous: "30", due: midnight))
        XCTAssertFalse(shouldAnimate(10, due: midnight))
        XCTAssertFalse(shouldAnimate(-1, due: midnight))
        XCTAssertFalse(shouldAnimate(3, due: midnight.addingTimeInterval(3)))
    }

    @MainActor
    func testPauseSurvivesRelaunchAndCanBeCancelled() async throws {
        let suite = "local.Dayflip.Tests.\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let monitor = IdleMonitor(preferences: prefs)
        monitor.delay = 300
        let end = Date(timeIntervalSinceNow: 3600)
        monitor.pausedUntil = end
        let reopened = IdleMonitor(preferences: prefs)
        reopened.delay = 300
        XCTAssertEqual(try XCTUnwrap(reopened.pausedUntil).timeIntervalSince(end), 0, accuracy: 0.001)
        reopened.pausedUntil = nil
        XCTAssertNil(monitor.pausedUntil)
        XCTAssertEqual(monitor.delay, 300)
        monitor.pausedUntil = Date(timeIntervalSinceNow: -1)
        XCTAssertNil(monitor.pausedUntil)
        monitor.pausedUntil = end
        monitor.delay = 0
        XCTAssertNil(monitor.pausedUntil)
        reopened.delay = 0
    }

    @MainActor
    func testDateReleaseUsesCurrentMinuteAndNightDoesNotAddLayers() async throws {
        _ = NSApplication.shared
        let clock = ClockView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900))
        let first = try XCTUnwrap(Calendar(identifier: .gregorian).date(
            from: DateComponents(year: 2026, month: 12, day: 29, hour: 23, minute: 15)
        ))
        XCTAssertTrue(StatusDate.isNight(at: first))
        let second = first.addingTimeInterval(60)
        let reading = ClockReading(date: first, use24Hour: true)
        let updated = ClockReading(date: second, use24Hour: true)
        clock.display(reading, animate: false)
        let layer = try XCTUnwrap(clock.layer)
        let tiles = try XCTUnwrap(layer.sublayers)
        XCTAssertEqual(tiles.count, 2)
        let original = tiles[0].contents as AnyObject?
        clock.display(reading, animate: false, dimmed: true)
        XCTAssertTrue(tiles[0].contents as AnyObject? === original)
        XCTAssertEqual(tiles[1].opacity, 1)
        XCTAssertEqual(layer.sublayers?.last?.opacity, 0.52)
        try savePreview(layer, as: "night")
        clock.display(reading, animate: false, previewDate: first)
        XCTAssertEqual(clock.accessibilityValue() as? String, StatusDate.title(for: first))
        XCTAssertEqual(tiles[0].opacity, 1)
        try savePreview(layer, as: "date")
        clock.display(updated, animate: true, previewDate: second)
        XCTAssertEqual(clock.accessibilityValue() as? String, StatusDate.title(for: second))
        clock.display(updated, animate: false)
        XCTAssertEqual(clock.accessibilityValue() as? String, updated.accessibilityText)
        XCTAssertEqual(layer.sublayers?.count, 2)
        XCTAssertTrue(tiles.allSatisfy { $0.sublayers?.first == nil })
    }
}
