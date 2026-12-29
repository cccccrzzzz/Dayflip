import AppKit
import XCTest
@testable import FlipClock

final class PresentationTests: XCTestCase {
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
            XCTAssertEqual(clock.frame, initial)
            XCTAssertTrue(clock.styleMask.contains(.titled))
            XCTAssertTrue(clock.contentView === view)
            XCTAssertNotNil(clock.standardWindowButton(.closeButton))
        }
    }

    @MainActor
    func testIdleAndHoverPanelsCannotShowTitleBars() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let idle = ScreenPanel(screen: screen, clock: ClockView(frame: screen.frame), role: .idle)
        let button = NSRect(x: screen.frame.midX, y: screen.frame.maxY - 22, width: 22, height: 22)
        let card = DateCard(info: .init(Date()), anchor: button, screen: screen)
        defer { idle.close(); card.close() }
        for panel in [idle as NSPanel, card as NSPanel] {
            XCTAssertFalse(panel.styleMask.contains(.titled))
            XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
            XCTAssertNil(panel.standardWindowButton(.closeButton))
        }
        XCTAssertEqual(idle.frame, screen.frame)
        XCTAssertFalse(card.canBecomeKey)
        XCTAssertTrue(card.acceptsMouseMovedEvents)
        XCTAssertFalse(card.canBecomeMain)
        XCTAssertLessThanOrEqual(card.frame.maxY, screen.visibleFrame.maxY - 5)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = try XCTUnwrap(card.contentView as? NSGlassEffectView)
            XCTAssertTrue(glass.contentView === card.calendarView)
            XCTAssertEqual(glass.style, .regular)
            XCTAssertNil(glass.tintColor)
            XCTAssertEqual(glass.cornerRadius, DateCardView.radius)
        }
        #endif
    }

    @MainActor
    func testPlacementOnSecondaryScreensAndAtEdges() async {
        for screen in [NSRect(x: 0, y: 0, width: 1440, height: 900),
                       NSRect(x: -1920, y: 300, width: 1920, height: 1080)] {
            for x in [screen.minX, screen.midX, screen.maxX - 24] {
                let button = NSRect(x: x, y: screen.maxY - 24, width: 24, height: 24)
                let card = DateCard.placement(size: NSSize(width: 280, height: 294), below: button, within: screen)
                XCTAssertTrue(screen.insetBy(dx: 8, dy: 8).contains(card))
                XCTAssertEqual(button.minY - card.maxY, 6)
                if x == screen.midX { XCTAssertEqual(button.midX, card.midX) }
            }
        }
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
            let screen = try XCTUnwrap(NSScreen.main)
            let panel = DateCard(info: info, anchor: NSRect(x: 500, y: screen.frame.maxY - 28,
                                                          width: 22, height: 28), screen: screen)
            defer { panel.close() }
            let view = panel.calendarView
            XCTAssertEqual(view.frame.height, CGFloat(90 + rows * 34))
            XCTAssertEqual(view.frame.size, panel.frame.size)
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
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved, location: view.center(for: hover),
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
        let screen = try XCTUnwrap(NSScreen.main)
        let panel = DateCard(info: .init(Date()), anchor: .zero, screen: screen)
        defer { panel.close() }
        let view = panel.calendarView
        let fields = view.subviews.compactMap { $0 as? NSTextField }
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            panel.appearance = NSAppearance(named: name)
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
