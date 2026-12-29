import Foundation

enum IdlePolicy {
    enum Decision: Equatable {
        case stop
        case wait(TimeInterval)
        case present
    }

    static func decide(
        delay: TimeInterval, idle: TimeInterval, inhibited: Bool, displayBusy: Bool
    ) -> Decision {
        guard !inhibited, delay.isFinite, delay > 0 else { return .stop }
        guard idle.isFinite, idle >= 0 else { return .wait(30) }
        if idle < delay { return .wait(max(0.25, delay - idle)) }
        return displayBusy ? .wait(30) : .present
    }
}
