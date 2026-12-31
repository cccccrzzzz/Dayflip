import AppKit
import XCTest
@testable import FlipClock

final class MotionTests: XCTestCase {
    @MainActor
    func testHalfTextureOrientationMatchesTheRestingFace() async throws {
        func snapshot(_ layer: CALayer) throws -> Data {
            let context = try XCTUnwrap(CGContext(
                data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 800,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            layer.render(in: context)
            return Data(bytes: try XCTUnwrap(context.data), count: 800 * 200)
        }
        let card = FlipCard()
        card.layer.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        card.show("17", scale: 1, animated: false)
        let resting = try snapshot(card.layer)
        try savePreview(card.layer, as: "still-17")
        card.show("29", caption: "DAY", scale: 1, animated: true)
        let leaves = try XCTUnwrap(card.layer.sublayers?.first?.sublayers)
        let composite = CALayer()
        composite.frame = card.layer.bounds
        for leaf in leaves.prefix(2) {
            let tile = CALayer()
            tile.bounds = leaf.bounds
            tile.anchorPoint = leaf.anchorPoint
            tile.position = leaf.position
            tile.contents = leaf.contents
            tile.contentsRect = leaf.contentsRect
            composite.addSublayer(tile)
        }
        try savePreview(composite, as: "slices-17")
        XCTAssertEqual(try snapshot(composite), resting)
    }

    @MainActor
    func testAllMotionsReverseOnTheSameTimelineWithoutGrowingLayers() async throws {
        for style in ClockStyle.allCases where style.motion != nil {
            let card = FlipCard(style: style)
            let rect = CGRect(x: 0, y: 0, width: style == .departures ? 120 : 200, height: 200)
            card.layer.frame = rect
            let start = CACurrentMediaTime()
            let duration = try XCTUnwrap(style.motion).duration(forDate: true)
            let time = style == .departures ? "1" : "41"
            let day = style == .departures ? "9" : "29"
            card.show(time, scale: 1, animated: false)
            let original = card.layer.contents as AnyObject?
            card.show(day, caption: "DAY", scale: 1, animated: true, at: start)
            let stack = try XCTUnwrap(card.layer.sublayers?.first)
            let timeline = try XCTUnwrap(card.transition)
            let parts = try XCTUnwrap(stack.sublayers)
            let animation: CAAnimation?
            switch style {
            case .classic, .departures, .studio:
                XCTAssertEqual(parts.count, 3)
                animation = parts[1].animation(forKey: "flip")
                XCTAssertEqual(animation?.duration, duration / 2)
            case .ghost:
                XCTAssertEqual(parts.count, 1)
                animation = parts[0].animation(forKey: "opacity")
            case .mono:
                XCTAssertEqual(parts.count, 2)
                animation = parts[0].animation(forKey: "position.y")
                XCTAssertNotNil(parts[1].animation(forKey: "opacity"))
            case .matrix:
                XCTAssertEqual(parts.count, 2)
                XCTAssertEqual(parts[0].sublayers?.count, 1)
                animation = parts[0].animation(forKey: "bounds.size.height")
                XCTAssertNotNil(parts[1].animation(forKey: "position.y"))
            case .pixel:
                XCTAssertEqual(parts.count, 1)
                let frames = try XCTUnwrap(parts[0].animation(forKey: "contentsRect") as? CAKeyframeAnimation)
                XCTAssertEqual(frames.calculationMode, .discrete)
                XCTAssertEqual(frames.values?.count, PixelScatter.frameCount)
                XCTAssertEqual(parts[0].magnificationFilter, .nearest)
                animation = frames
            case .glass, .braun, .terminal, .nixie, .word, .metro:
                XCTFail("Composed dials must not install a card timeline")
                continue
            }
            let motion = try XCTUnwrap(animation)
            XCTAssertFalse(motion.isRemovedOnCompletion)
            if style.motion != .flip { XCTAssertEqual(motion.duration, duration) }
            // Alternate on each side of mid-travel, before any completion can run.
            var t = start + duration * 0.62
            for i in 0..<81 {
                let up = i.isMultiple(of: 2)
                let before = timeline.position(at: t)
                card.show(up ? time : day, caption: up ? nil : "DAY", scale: 1,
                          animated: true, upward: up, at: t)
                XCTAssertEqual(timeline.position(at: t), before, accuracy: 0.0001)
                XCTAssertEqual(stack.speed, 1)
                XCTAssertEqual(timeline.returning, up)
                XCTAssertEqual(card.layer.sublayers?.count, 1)
                XCTAssertTrue(card.layer.sublayers?.first === stack)
                XCTAssertEqual(stack.sublayers?.count, parts.count)
                t += duration * 0.24
            }
            card.show(time, scale: 1, animated: false)
            XCTAssertNil(card.layer.sublayers?.first)
            XCTAssertTrue(card.layer.contents as AnyObject? === original)
        }
    }

    @MainActor
    func testManualViewsReuseTimeAndDateAfterLandingAndIgnoreRedundantLayout() async throws {
        _ = NSApplication.shared
        let date = Date(timeIntervalSinceReferenceDate: 765_432_100)
        let reading = ClockReading(date: date, use24Hour: true)
        let view = ClockView(frame: CGRect(x: 0, y: 0, width: 600, height: 360))
        func show(dateMode: Bool, animate: Bool) {
            view.display(reading, animate: animate, previewDate: dateMode ? date : nil, prepareDate: date)
        }
        for style in ClockStyle.allCases where style.motion != nil {
            view.style = style
            show(dateMode: false, animate: false)
            for job in view.preparations { await job.value }
            XCTAssertTrue(view.preparations.isEmpty)
            let cards = try XCTUnwrap(view.layer?.sublayers).filter { $0.contents != nil }
            let timeImages = cards.map { $0.contents as AnyObject? }
            show(dateMode: true, animate: true)
            let stacks = cards.map { $0.sublayers?.first }
            view.needsLayout = true
            view.layoutSubtreeIfNeeded()
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                XCTAssertTrue(stacks.allSatisfy { $0 != nil })
                for (card, stack) in zip(cards, stacks) {
                    XCTAssertTrue(card.sublayers?.first === stack)
                }
            }
            show(dateMode: true, animate: false)
            let dateImages = cards.map { $0.contents as AnyObject? }
            for i in 0..<10 {
                let dateMode = !i.isMultiple(of: 2)
                show(dateMode: dateMode, animate: true)
                show(dateMode: dateMode, animate: false)
                for (card, expected) in zip(cards, dateMode ? dateImages : timeImages) {
                    XCTAssertTrue(card.contents as AnyObject? === expected, "\(style) re-rendered after settling")
                    XCTAssertNil(card.sublayers?.first)
                }
                XCTAssertTrue(view.preparations.isEmpty)
            }
            view.endManualSession()
            XCTAssertTrue(view.preparations.isEmpty)
        }
    }

    @MainActor
    func testMinuteRolloverDoesNotQueueAReleaseBehindTheDate() async throws {
        for style in ClockStyle.allCases where style.motion != nil {
            let card = FlipCard(style: style)
            card.layer.frame = CGRect(x: 0, y: 0, width: 170, height: 170)
            let start = CACurrentMediaTime()
            card.show("59", scale: 1, animated: false)
            let original = card.layer.contents as AnyObject?
            card.show("29", caption: "DAY", scale: 1, animated: true, at: start)
            let stack = try XCTUnwrap(card.layer.sublayers?.first)
            let timeline = try XCTUnwrap(card.transition)
            let release = start + 0.08
            let before = timeline.position(at: release)
            card.show("00", scale: 1, animated: true, upward: true, at: release)
            XCTAssertTrue(card.layer.sublayers?.first === stack)
            XCTAssertEqual(stack.speed, 1)
            XCTAssertTrue(timeline.returning)
            XCTAssertEqual(timeline.position(at: release), before, accuracy: 0.0001)
            card.show("00", scale: 1, animated: false)
            XCTAssertFalse(card.layer.contents as AnyObject? === original)
            XCTAssertNil(card.layer.sublayers?.first)
        }
    }

    @MainActor
    func testCancelledPreparationCannotOverwriteResizedFace() async throws {
        let card = FlipCard(style: .studio)
        card.layer.frame = CGRect(x: 0, y: 0, width: 500, height: 500)
        card.show("02", scale: 1, animated: false)
        card.prepare(CardValue("15", caption: "DAY"))
        let obsolete = try XCTUnwrap(card.preparation)
        card.layer.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
        card.show("02", scale: 1, animated: false)
        XCTAssertTrue(obsolete.isCancelled)
        card.prepare(CardValue("16", caption: "DAY"))
        await card.preparation?.value
        await obsolete.value
        card.show("16", caption: "DAY", scale: 1, animated: false)
        let image = try XCTUnwrap(card.layer.contents as! CGImage?)
        XCTAssertEqual(image.width, 120)
        XCTAssertEqual(image.height, 120)
    }
}
