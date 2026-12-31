import AppKit
import XCTest
@testable import FlipClock

final class ReversibleFlipTests: XCTestCase {
    @MainActor
    func testReturnMirrorsTrackDelayKeyframesAndCurveWithoutNegativeSpeed() async throws {
        let host = CALayer()
        let timeline = CardTimeline(on: host, duration: 0.4, frameRate: .default)
        let leaf = CALayer()
        timeline.stack.addSublayer(leaf)
        timeline.add(leaf, "opacity", values: [0.2, 1, 0], times: [0, 0.25, 1],
                     curves: [.init(name: .linear), .init(controlPoints: 0.12, 0.18, 0.68, 0.92)],
                     delay: 0.04, length: 0.16)
        let now = CACurrentMediaTime()
        let end = timeline.play(from: 0.32, returning: true, at: now)
        let track = try XCTUnwrap(leaf.animation(forKey: "opacity") as? CAKeyframeAnimation)
        XCTAssertEqual(timeline.stack.speed, 1)
        XCTAssertEqual(track.speed, 1)
        XCTAssertEqual(track.beginTime, now + 0.12, accuracy: 0.00001)
        XCTAssertEqual(end, now + 0.32, accuracy: 0.00001)
        XCTAssertEqual(track.keyTimes, [0, 0.75, 1])
        XCTAssertEqual(track.values as? [CGFloat], [0, 1, 0.2])
        let curve = try XCTUnwrap(track.timingFunctions?.first)
        var point: [Float] = [0, 0]
        curve.getControlPoint(at: 1, values: &point)
        XCTAssertEqual(point[0], 0.32, accuracy: 0.00001)
        XCTAssertEqual(point[1], 0.08, accuracy: 0.00001)
        curve.getControlPoint(at: 2, values: &point)
        XCTAssertEqual(point[0], 0.88, accuracy: 0.00001)
        XCTAssertEqual(point[1], 0.82, accuracy: 0.00001)
    }

    @MainActor
    func testDateLeafDoesNotJumpAcrossTheHingeInOneRefresh() async throws {
        // Sample the authored timing curve and perspective at 60 Hz. The old
        // curve traversed over a third of a half-card in a single frame.
        for style in [ClockStyle.classic, .departures, .studio] {
            let card = FlipCard(style: style)
            card.layer.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            card.show("23", scale: 1, animated: false)
            card.show("12", caption: "MONTH", scale: 1, animated: true)
            let stack = try XCTUnwrap(card.transition?.stack)
            let top = try XCTUnwrap(stack.sublayers?[1])
            let animation = try XCTUnwrap(top.animation(forKey: "flip") as? CAKeyframeAnimation)
            let curve = try XCTUnwrap(animation.timingFunctions?.first)
            var a: [Float] = [0, 0], b: [Float] = [0, 0]
            curve.getControlPoint(at: 1, values: &a)
            curve.getControlPoint(at: 2, values: &b)
            func cubic(_ s: Double, _ index: Int) -> Double {
                3 * s * (1-s) * ((1-s) * Double(a[index]) + s * Double(b[index])) + s*s*s
            }
            var last = 1.0
            for tick in 1...Int(ceil(60 * animation.duration)) {
                let fraction = min(1, Double(tick) / (60 * animation.duration))
                var low = 0.0, high = 1.0
                for _ in 0..<18 {
                    let mid = (low + high) / 2
                    if cubic(mid, 0) < fraction { low = mid } else { high = mid }
                }
                let angle = cubic(high, 1) * .pi / 2
                let projection = stack.sublayerTransform.m34 * top.bounds.height
                let position = cos(angle) / (1 + projection * sin(angle))
                XCTAssertLessThan(abs(position - last), 0.15)
                last = position
            }
            XCTAssertEqual(last, 0, accuracy: 0.0001)
        }
    }

    @MainActor
    func testRapidTapsReverseInPlaceOnEitherSideOfHinge() async throws {
        let card = FlipCard()
        card.layer.frame = CGRect(x: 0, y: 0, width: 180, height: 180)
        card.show("59", scale: 1, animated: false)
        let original = try XCTUnwrap(card.layer.contents as AnyObject?)
        let start = CACurrentMediaTime()
        card.show("29", caption: "DAY", scale: 1, animated: true, at: start)
        let stack = try XCTUnwrap(card.layer.sublayers?.first)
        let timeline = try XCTUnwrap(card.transition)
        XCTAssertEqual(stack.speed, 1)
        let origin = timeline.position(at: start)
        let duration = try XCTUnwrap(ClockStyle.classic.motion).duration(forDate: true)
        for (i, fraction) in [0.22, 0.32, 0.76, 0.86, 1.04].enumerated() {
            let delta = fraction * duration
            let t = start + delta
            let before = timeline.position(at: t)
            let up = i.isMultiple(of: 2)
            card.show(up ? "59" : "29", caption: up ? nil : "DAY",
                      scale: 1, animated: true, upward: up, at: t)
            XCTAssertTrue(card.layer.sublayers?.first === stack)
            XCTAssertEqual(stack.speed, 1)
            XCTAssertEqual(timeline.returning, up)
            XCTAssertEqual(timeline.position(at: t), before, accuracy: 0.0001)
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
        let timeline = try XCTUnwrap(card.transition)
        XCTAssertEqual(stack.speed, 1)
        XCTAssertTrue(timeline.returning)
        let leaves = try XCTUnwrap(stack.sublayers)
        XCTAssertEqual(leaves.count, 3)
        let upper = try XCTUnwrap(leaves[1].animation(forKey: "flip") as? CAKeyframeAnimation)
        let lower = try XCTUnwrap(leaves[2].animation(forKey: "flip") as? CAKeyframeAnimation)
        XCTAssertEqual(lower.beginTime + lower.duration, upper.beginTime, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(lower.values?.first as? CGFloat), 0, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(lower.values?.last as? CGFloat), -.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(upper.values?.first as? CGFloat), .pi / 2, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(upper.values?.last as? CGFloat), 0, accuracy: 0.0001)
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
