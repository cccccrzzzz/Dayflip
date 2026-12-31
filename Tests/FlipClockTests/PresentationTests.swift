import AppKit
import XCTest
@testable import FlipClock

final class PresentationTests: XCTestCase {
    @MainActor
    func testCursorHidesImmediatelyAndBalancesRepeatedDisplayUpdates() async {
        var changes = [Bool]()
        let cursor = ClockCursor { changes.append($0) }
        cursor.isPresenting = false
        XCTAssertTrue(changes.isEmpty)
        cursor.isPresenting = true
        XCTAssertEqual(changes, [true])
        cursor.isPresenting = true
        cursor.isPresenting = false
        cursor.isPresenting = false
        XCTAssertEqual(changes, [true, false])
    }

    @MainActor
    func testCursorIsVisibleInMenuAndStaysVisibleIfClockCloses() async {
        _ = NSApplication.shared
        var changes = [Bool]()
        let cursor = ClockCursor { changes.append($0) }
        let menu = NSMenu()
        cursor.isPresenting = true
        cursor.menuWillOpen(menu)
        cursor.isPresenting = true
        XCTAssertEqual(changes, [true, false])
        cursor.menuDidClose(menu)
        XCTAssertEqual(changes, [true, false, true])
        cursor.menuWillOpen(menu)
        cursor.isPresenting = false
        cursor.menuDidClose(menu)
        XCTAssertEqual(changes, [true, false, true, false])
    }

    @MainActor
    func testEscapeClosesWithoutRestoringWindowControls() async throws {
        _ = NSApplication.shared
        let clock = ClockWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 320),
                                styleMask: ClockWindow.windowStyle, backing: .buffered, defer: false)
        clock.isReleasedWhenClosed = false
        clock.toggleFullScreen(nil)
        let closed = expectation(forNotification: NSWindow.willCloseNotification, object: clock)
        let esc = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: clock.windowNumber,
            context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53
        ))
        clock.sendEvent(esc)
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 0.1), .completed)
        XCTAssertFalse(clock.isVisible)
        XCTAssertFalse(clock.styleMask.contains(.titled))
    }

    @MainActor
    func testEachLogicalScreenHasOneClockAndFocusSurvivesReordering() async throws {
        _ = NSApplication.shared
        XCTAssertNil(ClockScreens([], keeping: nil, pointer: .zero))
        let screens = NSScreen.screens
        let chosen = try XCTUnwrap(screens.last)
        let pointer = NSPoint(x: chosen.frame.midX, y: chosen.frame.midY)
        let layout = try XCTUnwrap(ClockScreens(screens + screens, keeping: nil, pointer: pointer))
        XCTAssertEqual(layout.primary.frame, chosen.frame)
        XCTAssertEqual(layout.companions.count + 1, layout.all.count)
        XCTAssertEqual(layout.all.count, Set(screens.map { NSStringFromRect($0.frame) }).count)
        let reordered = try XCTUnwrap(ClockScreens(screens.reversed(), keeping: layout.primary.clockDisplayID,
                                                  pointer: .zero))
        XCTAssertEqual(reordered.primary.frame, layout.primary.frame)
        let single = try XCTUnwrap(ClockScreens([screens[0]], keeping: chosen.clockDisplayID, pointer: pointer))
        XCTAssertTrue(single.companions.isEmpty)
        XCTAssertEqual(single.primary.frame, screens[0].frame)
    }

    @MainActor
    func testSecondaryScreensHandleIdleAndManualInputSeparately() async throws {
        _ = NSApplication.shared
        for screen in NSScreen.screens {
            for role in [ScreenPanel.Role.idle, .companion] {
                let view = ClockView(frame: NSRect(origin: .zero, size: screen.frame.size))
                let panel = ScreenPanel(screen: screen, clock: view, role: role)
                defer { panel.close() }
                XCTAssertEqual(panel.frame, screen.frame)
                XCTAssertEqual(panel.canBecomeKey, role == .idle)
                XCTAssertTrue(panel.acceptsMouseMovedEvents)
                XCTAssertFalse(panel.canBecomeMain)
                var dismissed = false
                panel.onDismiss = { dismissed = true }
                var toggled = false
                panel.onToggleWindow = { toggled = true }
                let click = try XCTUnwrap(NSEvent.mouseEvent(
                    with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 2, pressure: 1
                ))
                if role == .idle { panel.sendEvent(click) } else { view.mouseDown(with: click) }
                XCTAssertEqual(dismissed, role == .idle)
                XCTAssertEqual(toggled, role == .companion)
            }
        }
    }

    @MainActor
    func testManualFaceHasNoWindowControlsAndRestoresWindow() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let clock = ClockWindow(contentRect: CGRect(x: 80, y: 130, width: 500, height: 340),
                                styleMask: ClockWindow.windowStyle, backing: .buffered, defer: false)
        clock.isReleasedWhenClosed = false
        defer { clock.close() }
        clock.center()
        let initial = clock.frame
        let view = ClockView(frame: clock.contentView!.bounds)
        clock.contentView = view
        for _ in 0..<3 {
            clock.toggleFullScreen(nil)
            XCTAssertTrue(clock.isImmersive)
            XCTAssertTrue(clock.acceptsMouseMovedEvents)
            XCTAssertEqual(clock.frame, screen.frame)
            XCTAssertFalse(clock.styleMask.contains(.titled))
            XCTAssertFalse(clock.hasShadow)
            XCTAssertFalse(clock.isMovable)
            XCTAssertTrue(clock.canBecomeKey)
            XCTAssertTrue(clock.contentView === view)
            for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                XCTAssertNil(clock.standardWindowButton(type)?.window)
            }
            clock.toggleFullScreen(nil)
            XCTAssertFalse(clock.isImmersive)
            XCTAssertFalse(clock.acceptsMouseMovedEvents)
            XCTAssertEqual(clock.frame, initial)
            XCTAssertTrue(clock.styleMask.contains(.titled))
            XCTAssertTrue(clock.contentView === view)
            XCTAssertNotNil(clock.standardWindowButton(.closeButton))
        }
    }

    @MainActor
    func testIdlePanelCannotShowTitleBar() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let idle = ScreenPanel(screen: screen, clock: ClockView(frame: screen.frame), role: .idle)
        defer { idle.close() }
        XCTAssertFalse(idle.styleMask.contains(.titled))
        XCTAssertTrue(idle.styleMask.contains(.nonactivatingPanel))
        XCTAssertNil(idle.standardWindowButton(.closeButton))
        XCTAssertEqual(idle.frame, screen.frame)
    }

    @MainActor
    func testCalendarUsesSystemPopoverWithoutExtraMaterial() async {
        _ = NSApplication.shared
        let card = DateCard(info: MonthCalendar(Date()))
        XCTAssertFalse(card.isShown)
        XCTAssertEqual(card.behavior, .applicationDefined)
        XCTAssertEqual(card.animates, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        XCTAssertTrue(card.contentViewController?.view === card.calendarView)
        XCTAssertEqual(card.contentSize, card.calendarView.frame.size)
        XCTAssertNil(card.calendarView.appearance)
    }

    @MainActor
    func testCalendarLayoutAndLunarHover() async throws {
        _ = NSApplication.shared
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        for (date, rows, hover) in [
            ("2026-12-29", 5, nil as Int?),
            ("2026-12-29", 5, 9),
            ("2026-08-31", 6, nil),
            ("2026-02-01", 4, nil)
        ] {
            let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: date + "T04:00:00Z"))
            let info = MonthCalendar(instant, timeZone: zone)
            let card = DateCard(info: info)
            let view = card.calendarView
            XCTAssertEqual(view.frame.height, CGFloat(90 + rows * 34))
            XCTAssertEqual(view.frame.size, card.contentSize)
            // AppKit insets the calendar within the popover window. Exercise
            // conversion from window coordinates without showing UI in tests.
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 340),
                                styleMask: .borderless, backing: .buffered, defer: false)
            defer { panel.close() }
            panel.contentView?.addSubview(view)
            view.setFrameOrigin(NSPoint(x: 20, y: 21))
            XCTAssertNil(view.day(at: NSPoint(x: 20, y: view.frame.height - 22)))
            if info.firstColumn != 0 {
                XCTAssertNil(view.day(at: NSPoint(x: 28, y: view.center(for: 1).y)))
            }
            for day in 1...info.dayCount {
                let position = view.center(for: day)
                XCTAssertTrue(view.bounds.insetBy(dx: 15, dy: 15).contains(position))
                XCTAssertEqual(view.day(at: position), day)
            }
            if let hover {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved,
                    location: view.convert(view.center(for: hover), to: nil),
                    modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 0, pressure: 0))
                view.mouseMoved(with: event)
                XCTAssertEqual(view.hoveredDay, hover)
                XCTAssertEqual(view.lunarText, info.lunarDate(for: hover))
                let underline = try XCTUnwrap(view.subviews.compactMap { $0 as? NSBox }.last)
                XCTAssertFalse(underline.isHidden)
                XCTAssertEqual(underline.frame.midX, view.center(for: hover).x)
            }
            let labels = view.subviews.compactMap { $0 as? NSTextField }
            XCTAssertEqual(labels.count, info.dayCount + 9)
            XCTAssertTrue(labels.contains { $0.stringValue == view.lunarText })
            let today = try XCTUnwrap(labels.first { $0.stringValue == String(info.today) })
            XCTAssertEqual(today.frame.midX, view.center(for: info.today).x)
            XCTAssertEqual(today.frame.midY, view.center(for: info.today).y)
            let circle = try XCTUnwrap(view.subviews.compactMap { $0 as? NSBox }.first)
            XCTAssertEqual(circle.fillColor, .systemRed)
            XCTAssertEqual(circle.cornerRadius, circle.frame.height / 2)
            XCTAssertEqual(circle.frame.midX, today.frame.midX)
            XCTAssertEqual(circle.frame.midY, today.frame.midY)
            XCTAssertFalse(labels.contains { $0.drawsBackground })
            XCTAssertTrue(view.layer?.backgroundColor == nil || view.layer?.backgroundColor?.alpha == 0)
            XCTAssertEqual(view.layer?.borderWidth ?? 0, 0)
            if hover != nil {
                let exitEvent = try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseExited, location: .zero,
                    modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 2, trackingNumber: 1, userData: nil))
                view.mouseExited(with: exitEvent)
                XCTAssertNil(view.hoveredDay)
                XCTAssertEqual(view.lunarText, info.lunarDate)
                XCTAssertEqual(view.subviews.compactMap { $0 as? NSBox }.last?.isHidden, true)
            }
        }
    }

    @MainActor
    func testCalendarUsesSystemLabelColorsInBothAppearances() async throws {
        _ = NSApplication.shared
        let view = DateCardView(info: MonthCalendar(Date()))
        let fields = view.subviews.compactMap { $0 as? NSTextField }
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            view.appearance = NSAppearance(named: name)
            XCTAssertEqual(view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), name)
            for day in 1...view.info.dayCount where day != view.info.today {
                let label = try XCTUnwrap(fields.first { $0.stringValue == String(day) })
                let weekend = [0, 6].contains(view.info.column(for: day))
                XCTAssertEqual(label.textColor, weekend ? .secondaryLabelColor : .labelColor)
                XCTAssertTrue(label.isDescendant(of: view))
            }
        }
    }
}
