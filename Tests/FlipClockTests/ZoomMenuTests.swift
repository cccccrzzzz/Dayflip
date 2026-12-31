import AppKit
import XCTest
@testable import FlipClock

@MainActor
final class ZoomMenuTests: XCTestCase {
    func testDragReusesCardsUntilReleaseAtSameTick() async throws {
        _ = NSApplication.shared
        let face = ClockView(frame: NSRect(x: 0, y: 0, width: 720, height: 420))
        face.display(ClockReading(date: Date(), use24Hour: true), animate: false)
        let card = try XCTUnwrap(face.layer?.sublayers?.first)
        let original = try XCTUnwrap(card.contents as AnyObject?)
        let width = card.frame.width
        for value in [-1, -5, -8, -3] {
            face.applyZoom(value, dragging: true)
            XCTAssertLessThan(card.frame.width, width)
            XCTAssertTrue(card.contents as AnyObject? === original)
        }
        face.applyZoom(-3, dragging: false)
        XCTAssertFalse(card.contents as AnyObject? === original)
        let sharp = try XCTUnwrap(card.contents as! CGImage?)
        XCTAssertEqual(sharp.width, Int(card.frame.width))
    }

    func testSliderMapsEveryTickInBothDirections() async throws {
        _ = NSApplication.shared
        var changes: [Int] = []
        let view = ZoomMenuView(zoom: 0) { value, dragging in
            XCTAssertFalse(dragging)
            changes.append(value)
        }
        let slider = try XCTUnwrap(view.subviews.compactMap { $0 as? NSSlider }.first)
        let labels = view.subviews.compactMap { $0 as? NSTextField }
        XCTAssertEqual(slider.minValue, 1)
        XCTAssertEqual(slider.maxValue, 15)
        XCTAssertEqual(slider.numberOfTickMarks, 15)
        XCTAssertTrue(slider.allowsTickMarkValuesOnly)
        XCTAssertTrue(slider.isContinuous)
        XCTAssertEqual(slider.integerValue, 11)

        for (offset, value) in ClockView.zoomRange.enumerated() {
            let index = offset + 1
            view.update(zoom: value)
            XCTAssertEqual(slider.integerValue, index)
            XCTAssertTrue(labels.contains { $0.stringValue == "\(index) / 15" })
            slider.integerValue = 16 - index
            XCTAssertTrue(slider.sendAction(slider.action, to: slider.target))
        }
        XCTAssertEqual(changes, Array(ClockView.zoomRange.reversed()))
    }

    func testStepButtonsRespectLimitsAndResetUsesDefault() async throws {
        _ = NSApplication.shared
        var changes: [Int] = []
        let view = ZoomMenuView(zoom: ClockView.zoomRange.lowerBound) { value, dragging in
            XCTAssertFalse(dragging)
            changes.append(value)
        }
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        let smaller = try XCTUnwrap(buttons.first { $0.toolTip == "缩小" })
        let larger = try XCTUnwrap(buttons.first { $0.toolTip == "放大" })
        let reset = try XCTUnwrap(buttons.first { $0.toolTip == "恢复默认大小" })
        XCTAssertFalse(smaller.isEnabled)
        XCTAssertTrue(larger.isEnabled)
        larger.performClick(nil)
        view.update(zoom: ClockView.zoomRange.upperBound)
        XCTAssertFalse(larger.isEnabled)
        XCTAssertTrue(smaller.isEnabled)
        smaller.performClick(nil)
        XCTAssertTrue(reset.isEnabled)
        reset.performClick(nil)
        XCTAssertEqual(changes, [-9, 3, 0])
        view.update(zoom: 0)
        XCTAssertFalse(reset.isEnabled)
        XCTAssertTrue(smaller.isEnabled && larger.isEnabled)
    }
}
