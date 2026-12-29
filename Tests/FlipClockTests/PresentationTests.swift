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
        XCTAssertTrue(card.ignoresMouseEvents)
        XCTAssertLessThanOrEqual(card.frame.maxY, screen.visibleFrame.maxY - 5)
    }

    @MainActor
    func testPlacementOnSecondaryScreensAndAtEdges() async {
        for screen in [NSRect(x: 0, y: 0, width: 1440, height: 900),
                       NSRect(x: -1920, y: 300, width: 1920, height: 1080)] {
            for x in [screen.minX, screen.midX, screen.maxX - 24] {
                let button = NSRect(x: x, y: screen.maxY - 24, width: 24, height: 24)
                let card = DateCard.placement(size: NSSize(width: 280, height: 100), below: button, within: screen)
                XCTAssertTrue(screen.insetBy(dx: 8, dy: 8).contains(card))
                XCTAssertEqual(button.minY - card.maxY, 6)
                if x == screen.midX { XCTAssertEqual(button.midX, card.midX) }
            }
        }
    }

    @MainActor
    func testHoverCardShowsLocalDateAndUnambiguousISOWeek() async throws {
        _ = NSApplication.shared
        for (date, label, name) in [
            ("2026-12-29", "第 53 周", "hover"),
            ("2027-01-01", "2026 年第 53 周", "hover-new-year"),
            ("2026-02-05", "第 6 周", "hover-single")
        ] {
            let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: date + "T12:00:00Z"))
            let info = StatusDate.Info(instant, timeZone: .gmt)
            XCTAssertEqual(info.weekLabel, label)
            let view = DateCardView(info: info)
            let w = Int(view.frame.width) * 3, h = Int(view.frame.height) * 3
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
            let graphics = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphics
            graphics.cgContext.scaleBy(x: 3, y: 3)
            view.draw(view.bounds)
            NSGraphicsContext.restoreGraphicsState()
            XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 0)
            XCTAssertEqual(bitmap.colorAt(x: w / 2, y: h / 2)?.alphaComponent, 1)
            if let folder = ProcessInfo.processInfo.environment["FLIPCLOCK_PREVIEWS"] {
                let directory = URL(fileURLWithPath: folder, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: directory.appendingPathComponent("\(name).png"))
            }
        }
    }
}
