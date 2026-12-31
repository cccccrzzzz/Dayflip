import AppKit
import XCTest
@testable import FlipClock

@MainActor
final class DialFaceTests: XCTestCase {
    func testSpaceZoomAndStyleSwitchKeepOneActiveDial() async throws {
        _ = NSApplication.shared
        let now = Date(timeIntervalSinceReferenceDate: 550_481_327)
        let time = ClockReading(date: now, use24Hour: false)
        let clock = ClockView(frame: CGRect(x: 0, y: 0, width: 920, height: 600))
        let root = try XCTUnwrap(clock.layer)
        clock.display(time, animate: false, previewDate: now, dimmed: true)
        for style in ClockStyle.allCases where style.canvasSize != nil {
            clock.style = style
            XCTAssertNil(style.motion)
            XCTAssertTrue(clock.isShowingDate)
            XCTAssertEqual(clock.accessibilityValue() as? String, StatusDate.title(for: now))
            let active = try XCTUnwrap(root.sublayers?.dropLast().last)
            let width = active.frame.width
            clock.applyZoom(-6, dragging: true)
            XCTAssertLessThan(active.frame.width, width)
            clock.applyZoom(0, dragging: false)
            XCTAssertEqual(active.frame.width, width, accuracy: 0.001)
            for index in 0..<12 {
                let preview = index.isMultiple(of: 2)
                clock.display(time, animate: true, previewDate: preview ? now : nil)
                XCTAssertEqual(clock.isShowingDate, preview)
                XCTAssertTrue(root.sublayers?.last === active)
            }
            clock.display(time, animate: false, previewDate: now, dimmed: true)
            XCTAssertEqual(root.sublayers?.last?.opacity, style.isLight ? 0.72 : 0.52)
            clock.style = .classic
            XCTAssertNil(active.superlayer)
            XCTAssertEqual(root.sublayers?.count, 3)
            XCTAssertTrue(clock.subviews.isEmpty)
        }
    }

    func testGlassDoesNotInterceptEventsOrLeaveHostingViewBehind() async throws {
        _ = NSApplication.shared
        let clock = ClockView(frame: CGRect(x: 0, y: 0, width: 1000, height: 640))
        clock.style = .glass
        let time = ClockReading(date: Date(), use24Hour: true)
        clock.display(time, animate: false)
        let fallback = try XCTUnwrap(clock.layer?.sublayers?.last?.sublayers?.first as? CAShapeLayer)
        XCTAssertNotNil(fallback.path)
        let window = NSPanel(contentRect: clock.bounds, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = clock
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let host = try XCTUnwrap(clock.subviews.first)
            XCTAssertEqual(clock.subviews.count, 1)
            for zoom in [-10, -3, 0, 4] {
                clock.applyZoom(zoom, dragging: false)
                let material = try XCTUnwrap(host.layer)
                let face = try XCTUnwrap(fallback.superlayer)
                XCTAssertEqual(material.frame.minX, face.frame.minX, accuracy: 1)
                XCTAssertEqual(material.frame.width, face.frame.width, accuracy: 1)
                XCTAssertLessThanOrEqual(host.bounds.width * window.backingScaleFactor, 761)
                XCTAssertTrue(clock.hitTest(CGPoint(x: 350, y: 303)) === clock)
            }
        }
        #endif
        clock.style = .terminal
        XCTAssertTrue(clock.subviews.isEmpty)
        XCTAssertEqual(clock.layer?.sublayers?.count, 1)
    }

    func testTerminalBlinkAndUnchangedDigits() async throws {
        _ = NSApplication.shared
        let face = TerminalFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.terminal.canvasSize))
        let date = Date(timeIntervalSinceReferenceDate: 3600)
        func update(_ instant: Date) {
            face.update(reading: ClockReading(date: instant, use24Hour: true), date: nil,
                        now: instant, scale: 1, animated: true)
        }
        update(date)
        let parts = try XCTUnwrap(face.layer.sublayers)
        let cursor = try XCTUnwrap(parts.last)
        XCTAssertEqual(cursor.animation(forKey: "blink") != nil,
                       !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let cells = parts.compactMap { $0 as? CAShapeLayer }.filter { $0.frame.width == 322 }
        XCTAssertEqual(cells.count, 5)
        let paths = cells.map(\.path)
        update(date.addingTimeInterval(60))
        XCTAssertEqual(cells.indices.filter { cells[$0].path != paths[$0] }, [4])
    }

    func testSpaceAdvancesAndStationSignStaysPut() async throws {
        _ = NSApplication.shared
        let font = NSFont.monospacedSystemFont(ofSize: 50, weight: .regular)
        let words = CardArtwork.outlines("A B", font: font, tracking: 0)
        let adjacent = CardArtwork.outlines("AB", font: font, tracking: 0)
        XCTAssertGreaterThan(words.boundingBoxOfPath.width, adjacent.boundingBoxOfPath.width)
        let face = MetroFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.metro.canvasSize))
        let now = Date()
        let reading = ClockReading(date: now, use24Hour: true)
        face.update(reading: reading, date: nil, now: now, scale: 2, animated: false)
        let sign = try XCTUnwrap(face.layer.sublayers)
        face.update(reading: reading, date: now, now: now, scale: 2, animated: true)
        XCTAssertEqual(face.layer.sublayers, sign)
        XCTAssertEqual(sign.filter { $0.animation(forKey: "arrive") != nil }.count, 1)
        XCTAssertTrue(sign.allSatisfy { face.layer.bounds.contains($0.frame) })
    }
}
