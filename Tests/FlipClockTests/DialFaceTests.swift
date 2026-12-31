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

    func testTerminalBlinkAndUnchangedDigits() async throws {
        _ = NSApplication.shared
        let face = TerminalFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.terminal.canvasSize))
        let date = Date(timeIntervalSinceReferenceDate: 3600)
        func update(_ instant: Date) {
            face.update(reading: ClockReading(date: instant, use24Hour: true), date: nil,
                        scale: 1, animated: true)
        }
        update(date)
        let parts = try XCTUnwrap(face.layer.sublayers)
        let cursor = try XCTUnwrap(parts.last)
        XCTAssertEqual(cursor.animation(forKey: "blink") != nil,
                       !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        XCTAssertLessThan(cursor.bounds.height, cursor.bounds.width / 4)
        let cells = parts.prefix(5).compactMap { $0 as? CAShapeLayer }
        XCTAssertEqual(cells.count, 5)
        let paths = cells.map(\.path)
        update(date.addingTimeInterval(60))
        XCTAssertEqual(cells.indices.filter { cells[$0].path != paths[$0] }, [4])
    }

    func testMetroOnlyMovesChangedDigitsAndReusesSeparator() async throws {
        _ = NSApplication.shared
        let face = MetroFace()
        face.layer.bounds = CGRect(origin: .zero, size: try XCTUnwrap(ClockStyle.metro.canvasSize))
        let now = try XCTUnwrap(Calendar(identifier: .gregorian).date(
            from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 41)
        ))
        let reading = ClockReading(date: now, use24Hour: true)
        face.update(reading: reading, date: nil, scale: 2, animated: false)
        let sign = try XCTUnwrap(face.layer.sublayers)
        let bullets = sign.filter { $0.cornerRadius > 0 }
        XCTAssertEqual(bullets.count, 2)
        XCTAssertTrue(bullets.allSatisfy { !$0.isHidden })
        let next = ClockReading(date: now.addingTimeInterval(60), use24Hour: false)
        face.update(reading: next, date: nil, scale: 2, animated: true)
        XCTAssertEqual(sign.filter { $0.animation(forKey: "arrive") != nil }.count, 1)
        XCTAssertTrue(bullets.allSatisfy { ($0.sublayers?.first as? CAShapeLayer)?.path != nil })
        face.update(reading: next, date: now, scale: 2, animated: true)
        XCTAssertTrue(bullets.allSatisfy { $0.isHidden })
        XCTAssertEqual(face.layer.sublayers, sign)
        XCTAssertTrue(sign.allSatisfy { face.layer.bounds.contains($0.frame) })
        face.update(reading: reading, date: nil, scale: 2, animated: false)
        XCTAssertTrue(bullets.allSatisfy { ($0.sublayers?.first as? CAShapeLayer)?.path == nil })
    }
}
