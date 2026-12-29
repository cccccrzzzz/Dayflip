import Foundation
import XCTest
@testable import FlipClock

final class IdlePolicyTests: XCTestCase {
    private func decision(
        delay: TimeInterval = 300, idle: TimeInterval = 300,
        inhibited: Bool = false, busy: Bool = false
    ) -> IdlePolicy.Decision {
        IdlePolicy.decide(delay: delay, idle: idle, inhibited: inhibited, displayBusy: busy)
    }

    func testDisabledOrInhibitedStopsChecks() {
        for delay in [0, -1, Double.infinity, Double.nan] {
            XCTAssertEqual(decision(delay: delay), .stop)
        }
        XCTAssertEqual(decision(inhibited: true), .stop)
        XCTAssertEqual(decision(idle: .nan, inhibited: true, busy: true), .stop)
    }

    func testInvalidIdleTimeRetriesLater() {
        for idle in [-1, Double.infinity, -Double.infinity, Double.nan] {
            XCTAssertEqual(decision(idle: idle), .wait(30))
        }
    }

    func testWaitsForRemainingTimeWithMinimumInterval() {
        XCTAssertEqual(decision(idle: 0), .wait(300))
        XCTAssertEqual(decision(idle: 150.5, busy: true), .wait(149.5))
        XCTAssertEqual(decision(idle: 299.75), .wait(0.25))
        XCTAssertEqual(decision(idle: 299.99), .wait(0.25))
    }

    func testThresholdAndBusyDisplay() {
        for idle in [300.0, 301.0] {
            XCTAssertEqual(decision(idle: idle), .present)
            XCTAssertEqual(decision(idle: idle, busy: true), .wait(30))
        }
    }
}
