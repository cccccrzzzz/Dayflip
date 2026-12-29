import AppKit
import XCTest
@testable import FlipClock

final class PresentationTests: XCTestCase {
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
        let idle = IdlePanel(screen: screen, clock: ClockView(frame: screen.frame))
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
        for (date, rows, name, hover) in [
            ("2026-12-29", 5, "calendar", nil as Int?),
            ("2026-12-29", 5, "calendar-hover", 9),
            ("2026-08-31", 6, "calendar-six", nil),
            ("2026-02-01", 4, "calendar-four", nil)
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
                let lens = try XCTUnwrap(view.layer?.sublayers?.first { $0 is CAGradientLayer })
                XCTAssertFalse(lens.isHidden)
                XCTAssertEqual(lens.position, view.center(for: hover))
            }
            let w = Int(view.frame.width) * 2, h = Int(view.frame.height) * 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(view.image(scale: 2)))
            XCTAssertEqual(bitmap.pixelsWide, w)
            XCTAssertEqual(bitmap.pixelsHigh, h)
            XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 0)
            // The backdrop must show through between rows, even while a date is hovered.
            XCTAssertEqual(bitmap.colorAt(x: w / 2, y: 86)?.alphaComponent, 0)
            let p = view.center(for: info.today)
            let circle = try XCTUnwrap(bitmap.colorAt(x: Int(p.x * 2), y: h - Int(p.y * 2) - 24))
            XCTAssertGreaterThan(circle.redComponent, 0.9)
            XCTAssertLessThan(circle.greenComponent, 0.4)
            if hover != nil {
                let exitEvent = try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseExited, location: .zero,
                    modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 2, trackingNumber: 1, userData: nil))
                view.mouseExited(with: exitEvent)
                XCTAssertNil(view.hoveredDay)
                XCTAssertEqual(view.lunarText, info.lunarDate)
                XCTAssertEqual(view.layer?.sublayers?.first { $0 is CAGradientLayer }?.isHidden, true)
            }
            if let folder = ProcessInfo.processInfo.environment["FLIPCLOCK_PREVIEWS"] {
                let directory = URL(fileURLWithPath: folder, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: directory.appendingPathComponent("\(name)-foreground.png"))
            }
        }
    }

    @MainActor
    func testCalendarInkFollowsWindowAppearance() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let panel = DateCard(info: .init(Date()), anchor: .zero, screen: screen)
        defer { panel.close() }
        let view = panel.calendarView
        let day = try XCTUnwrap((1...7).first {
            (1...5).contains(view.info.column(for: $0)) && $0 != view.info.today
        })
        let point = view.center(for: day)
        for dark in [false, true] {
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(view.image(scale: 2)))
            let x = Int(point.x * 2)
            let y = bitmap.pixelsHigh - Int(point.y * 2)
            var samples = 0
            for i in (x-10)...(x+10) {
                for j in (y-12)...(y+12) {
                    guard let color = bitmap.colorAt(x: i, y: j), color.alphaComponent > 0.85 else { continue }
                    XCTAssertEqual(color.redComponent > 0.5, dark)
                    samples += 1
                }
            }
            XCTAssertGreaterThan(samples, 5)
        }
    }
}
