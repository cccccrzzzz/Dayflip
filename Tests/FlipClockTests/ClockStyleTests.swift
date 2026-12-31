import AppKit
import XCTest
@testable import FlipClock

final class ClockStyleTests: XCTestCase {
    func testStyleCycleAndUpgradeDefaults() {
        XCTAssertEqual(ClockStyle(preference: nil), .classic)
        XCTAssertEqual(ClockStyle(preference: "unknown"), .classic)
        XCTAssertEqual(ClockStyle.classic.neighbor(previous: true), .metro)
        XCTAssertEqual(ClockStyle.studio.neighbor(previous: false), .pixel)
        XCTAssertEqual(ClockStyle.pixel.neighbor(previous: false), .terminal)
        for retired in ["glass", "braun"] {
            XCTAssertEqual(ClockStyle(preference: retired), .classic)
        }
        XCTAssertEqual(ClockStyle.metro.neighbor(previous: false), .classic)
        for style in ClockStyle.allCases {
            XCTAssertEqual(ClockStyle(preference: style.rawValue), style)
            XCTAssertEqual(style.neighbor(previous: true).neighbor(previous: false), style)
        }
    }

    @MainActor
    func testEveryLayoutFitsWithIntegralHinges() async {
        for size in [CGSize(width: 320, height: 180), CGSize(width: 1470, height: 956),
                     CGSize(width: 897, height: 1243), CGSize(width: 3440, height: 1001)] {
            for scale: CGFloat in [1, 2] {
                for zoom in ClockView.zoomRange {
                    for style in ClockStyle.allCases {
                        let layout = ClockLayout(size: size, scale: scale, zoom: zoom, style: style)
                        XCTAssertEqual(layout.frames.count, style.tileCount)
                        for (i, frame) in layout.frames.enumerated() {
                            XCTAssertTrue(CGRect(origin: .zero, size: size).contains(frame))
                            XCTAssertEqual(frame.midY * scale, (frame.midY * scale).rounded(), accuracy: 0.0001)
                            if i > 0 { XCTAssertLessThan(layout.frames[i-1].maxX, frame.minX) }
                        }
                    }
                }
            }
        }
    }

    @MainActor
    func testAllStylesUseOnlyActiveTilesAndRenderTimeAndDate() async throws {
        _ = NSApplication.shared
        let clock = ClockView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900))
        let layer = try XCTUnwrap(clock.layer)
        for style in ClockStyle.allCases {
            var calendar = Calendar(identifier: .gregorian)
            // Keep the public gallery independent of the machine rendering it.
            if style == .metro { calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai")) }
            let date = try XCTUnwrap(calendar.date(
                from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 41)
            ))
            let time = ClockReading(date: date, use24Hour: true, calendar: calendar)
            let am = ClockReading(date: date, use24Hour: false, calendar: calendar)
            clock.style = style
            clock.display(time, animate: false)
            let roots = try XCTUnwrap(layer.sublayers)
            let tiles = roots.prefix(style.canvasSize == nil ? style.tileCount : 0)
            if let canvas = style.canvasSize {
                let dial = try XCTUnwrap(roots.last)
                XCTAssertEqual(dial.bounds.size, canvas)
                XCTAssertFalse(dial.sublayers?.isEmpty ?? true)
                XCTAssertTrue(clock.preparations.isEmpty)
            }
            for tile in tiles {
                let image = try XCTUnwrap(tile.contents as! CGImage?)
                XCTAssertEqual(image.bitsPerPixel, 8)
                if style == .matrix { XCTAssertEqual(image.colorSpace?.model, .indexed) }
            }
            XCTAssertEqual(roots.count, style.tileCount + (style == .mono ? 1 : 0))
            XCTAssertEqual(clock.accessibilityValue() as? String, time.accessibilityText)
            try savePreview(layer, as: "style-\(style.rawValue)")
            clock.display(am, animate: false)
            try savePreview(layer, as: "am-\(style.rawValue)")
            clock.display(am, animate: false, previewDate: date)
            XCTAssertEqual(clock.accessibilityValue() as? String, StatusDate.title(for: date))
            try savePreview(layer, as: "date-\(style.rawValue)")
            clock.display(time, animate: false, dimmed: true)
            try savePreview(layer, as: "night-\(style.rawValue)")
            XCTAssertTrue(tiles.allSatisfy { $0.sublayers?.first == nil })
            XCTAssertEqual(layer.sublayers?.last?.opacity, style.isLight ? 0.72 : 0.52)
            XCTAssertTrue(tiles.allSatisfy { $0.opacity == 1 })
        }
    }

    @MainActor
    func testChangingStyleWhileHoldingSpaceKeepsDateAndDimming() async throws {
        _ = NSApplication.shared
        let clock = ClockView(frame: NSRect(x: 0, y: 0, width: 750, height: 440))
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let time = ClockReading(date: date, use24Hour: false)
        let layer = try XCTUnwrap(clock.layer)
        clock.display(time, animate: false, dimmed: true)
        clock.display(time, animate: true, previewDate: date, dimmed: true)
        clock.style = .mono
        XCTAssertEqual(clock.accessibilityValue() as? String, StatusDate.title(for: date))
        let mark = try XCTUnwrap(layer.sublayers?[2])
        let slash = try XCTUnwrap(mark.contents as AnyObject?)
        XCTAssertEqual(layer.sublayers?.last?.opacity, 0.72)
        clock.display(time, animate: true, dimmed: true)
        clock.display(time, animate: false, dimmed: true)
        XCTAssertFalse(mark.contents as AnyObject? === slash)
        XCTAssertEqual(clock.accessibilityValue() as? String, time.accessibilityText)
        clock.style = .departures
        XCTAssertNil(mark.superlayer)
        XCTAssertEqual(layer.sublayers?.count, 5)
        XCTAssertEqual(layer.sublayers?.last?.opacity, 0.52)
        XCTAssertTrue(layer.sublayers?.prefix(4).allSatisfy { $0.opacity == 1 && $0.contents != nil } == true)
    }

    @MainActor
    func testMatrixBoundsBackingImageEvenAtLargeSizes() async throws {
        let card = FlipCard(style: .matrix)
        card.layer.frame = CGRect(x: 0, y: 0, width: 1600, height: 1600)
        card.show("58", scale: 2, animated: false)
        let image = try XCTUnwrap(card.layer.contents as! CGImage?)
        XCTAssertEqual(image.width, 800)
        XCTAssertEqual(image.height, 800)
        card.layer.frame = CGRect(x: 0, y: 0, width: 840, height: 840)
        card.show("58", scale: 2, animated: false)
        XCTAssertTrue(card.layer.contents as AnyObject? === image)
        card.layer.frame = CGRect(x: 0, y: 0, width: 150, height: 150)
        card.show("58", scale: 2, animated: false)
        let small = try XCTUnwrap(card.layer.contents as! CGImage?)
        XCTAssertEqual(small.width, 300)
    }

    @MainActor
    func testDeparturesChangesOnlyAffectedDigitsAndCleansUpOnStyleSwitch() async throws {
        _ = NSApplication.shared
        let clock = ClockView(frame: NSRect(x: 0, y: 0, width: 700, height: 440))
        clock.style = .departures
        let layer = try XCTUnwrap(clock.layer)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        func show(_ minute: Int, animated: Bool) {
            let date = Date(timeIntervalSinceReferenceDate: Double(minute * 60))
            clock.display(ClockReading(date: date, use24Hour: true, calendar: utc), animate: animated)
        }
        for (start, changed) in [(581, [3]), (589, [2, 3]), (599, [0, 1, 2, 3]), (1439, [0, 1, 2, 3])] {
            show(start, animated: false)
            let tiles = try XCTUnwrap(layer.sublayers)
            let old = tiles.map { $0.contents as AnyObject? }
            show(start+1, animated: true)
            let replaced = tiles.indices.filter { tiles[$0].contents as AnyObject? !== old[$0] }
            XCTAssertEqual(replaced, changed)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                XCTAssertEqual(tiles.indices.filter { tiles[$0].sublayers?.first != nil }, changed)
            }
        }
        let prior = try XCTUnwrap(layer.sublayers)
        clock.style = .classic
        XCTAssertTrue(prior.allSatisfy { $0.superlayer == nil })
        XCTAssertEqual(layer.sublayers?.count, 2)
        XCTAssertTrue(layer.sublayers?.allSatisfy { $0.contents != nil } == true)
    }

    @MainActor
    func testLocalArrowKeysAcceptFunctionFlagsAndIgnoreRepeats() async throws {
        _ = NSApplication.shared
        let window = ClockWindow(contentRect: .zero, styleMask: ClockWindow.windowStyle,
                                 backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var previous = [Bool]()
        window.onCycleStyle = { previous.append($0) }
        for (code, repeatPress): (UInt16, Bool) in [(123, false), (124, false), (124, true)] {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad], timestamp: 0,
                windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: repeatPress, keyCode: code
            ))
            window.sendEvent(event)
        }
        XCTAssertEqual(previous, [true, false])
    }
}
