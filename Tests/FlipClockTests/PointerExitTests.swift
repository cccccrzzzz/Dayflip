import AppKit
import XCTest
@testable import FlipClock

@MainActor
final class PointerExitTests: XCTestCase {
    // Construct an app-local event without moving the user's pointer.
    private func move(_ delta: Int64, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                          mouseCursorPosition: .zero, mouseButton: .left))
        event.timestamp = UInt64(time * 1_000_000_000)
        event.setIntegerValueField(.mouseEventDeltaX, value: delta)
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    func testManualExitIgnoresStationaryEventsAndMenuTracking() async throws {
        _ = NSApplication.shared
        let cursor = ClockCursor { _ in }
        let menu = NSMenu()
        let beforeOpening = try move(8, at: 1)
        cursor.isPresenting = true
        XCTAssertFalse(cursor.shouldDismiss(on: beforeOpening))
        XCTAssertFalse(cursor.shouldDismiss(on: try move(0)))
        XCTAssertFalse(cursor.shouldDismiss(on: try move(1)))
        XCTAssertTrue(cursor.shouldDismiss(on: try move(-8)))

        cursor.menuWillOpen(menu)
        let duringMenu = try move(16)
        XCTAssertFalse(cursor.shouldDismiss(on: duringMenu))
        cursor.menuDidClose(menu)
        XCTAssertFalse(cursor.shouldDismiss(on: duringMenu))
        XCTAssertTrue(cursor.shouldDismiss(on: try move(4)))
        cursor.restore()
        XCTAssertFalse(cursor.shouldDismiss(on: try move(16)))
    }

    func testBothManualSurfacesForwardMovesAndIdleKeepsItsOwnExit() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let main = ClockWindow(contentRect: screen.visibleFrame, styleMask: ClockWindow.windowStyle,
                               backing: .buffered, defer: false)
        main.isReleasedWhenClosed = false
        defer { main.close() }
        var moves = 0
        main.onPointerMove = { _ in moves += 1 }
        let event = try move(7)
        main.toggleFullScreen(nil)
        main.sendEvent(event)
        XCTAssertEqual(moves, 1)
        main.toggleFullScreen(nil)
        main.sendEvent(event)
        XCTAssertEqual(moves, 1)
        for role in [ScreenPanel.Role.companion, .idle] {
            let panel = ScreenPanel(screen: screen, clock: ClockView(frame: screen.frame), role: role)
            defer { panel.close() }
            var dismissed = false
            panel.onDismiss = { dismissed = true }
            panel.onPointerMove = main.onPointerMove
            panel.sendEvent(event)
            XCTAssertEqual(dismissed, role == .idle)
            XCTAssertEqual(moves, 2)
        }
    }
}
