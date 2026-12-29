import AppKit
import XCTest
@testable import FlipClock

final class ReversibleFlipTests: XCTestCase {
    @MainActor
    func testRapidTapsReverseInPlaceOnEitherSideOfHinge() async throws {
        let card = FlipCard()
        card.layer.frame = CGRect(x: 0, y: 0, width: 180, height: 180)
        card.show("59", scale: 1, animated: false)
        let original = try XCTUnwrap(card.layer.contents as AnyObject?)
        let start = CACurrentMediaTime()
        card.show("29", caption: "DAY", scale: 1, animated: true, at: start)
        let stack = try XCTUnwrap(card.layer.sublayers?.first)
        XCTAssertEqual(stack.speed, 1)
        let origin = stack.convertTime(start, from: nil)
        let duration = ClockStyle.classic.motion.duration(forDate: true)
        for (i, fraction) in [0.22, 0.32, 0.76, 0.86, 1.04].enumerated() {
            let delta = fraction * duration
            let t = start + delta
            let before = stack.convertTime(t, from: nil)
            let up = i.isMultiple(of: 2)
            card.show(up ? "59" : "29", caption: up ? nil : "DAY",
                      scale: 1, animated: true, upward: up, at: t)
            XCTAssertTrue(card.layer.sublayers?.first === stack)
            XCTAssertEqual(stack.speed, up ? -1 : 1)
            XCTAssertEqual(stack.convertTime(t, from: nil), before, accuracy: 0.0001)
            XCTAssertGreaterThan(before, origin)
            XCTAssertLessThan(before, origin + duration)
        }
        // A nonanimated update (e.g. Reduce Motion) settles on the actual target.
        card.show("59", scale: 1, animated: false)
        XCTAssertNil(card.layer.sublayers?.first)
        XCTAssertTrue(card.layer.contents as AnyObject? === original)
    }

    @MainActor
    func testReleaseFromRestAndQueuedMinuteChange() async throws {
        let card = FlipCard()
        card.layer.frame = CGRect(x: 0, y: 0, width: 180, height: 180)
        card.show("29", caption: "DAY", scale: 1, animated: false)
        // Simulate a delayed main-thread callback without waiting half a second.
        card.show("59", scale: 1, animated: true, upward: true, at: CACurrentMediaTime() - 1)
        let stack = try XCTUnwrap(card.layer.sublayers?.first)
        XCTAssertEqual(stack.speed, -1)
        let leaves = try XCTUnwrap(stack.sublayers)
        XCTAssertEqual(leaves.count, 3)
        let upper = try XCTUnwrap(leaves[1].animation(forKey: "flip") as? CAKeyframeAnimation)
        let lower = try XCTUnwrap(leaves[2].animation(forKey: "flip") as? CAKeyframeAnimation)
        XCTAssertEqual(upper.beginTime + upper.duration, lower.beginTime, accuracy: 0.0001)
        XCTAssertFalse(upper.isRemovedOnCompletion)
        XCTAssertFalse(lower.isRemovedOnCompletion)
        card.show("00", scale: 1, animated: true)
        XCTAssertTrue(card.layer.sublayers?.first === stack)
        for _ in 0..<40 where stack.superlayer != nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertNil(stack.superlayer)
        let minute = try XCTUnwrap(card.layer.sublayers?.first)
        XCTAssertEqual(minute.speed, 1)
        let target = try XCTUnwrap(card.layer.contents as AnyObject?)
        card.show("00", scale: 1, animated: false)
        XCTAssertNil(card.layer.sublayers?.first)
        XCTAssertTrue(card.layer.contents as AnyObject? === target)
    }
}
