import AppKit
import IOKit.pwr_mgt

/// Uses only elapsed input time. No keyboard event tap or global event monitor.
@MainActor
final class IdleMonitor: NSObject {
    enum Mode { case waiting, manual, overlay }

    var show: () -> Void = {}
    var dismiss: () -> Void = {}
    var delay: TimeInterval = 0 {
        didSet {
            if delay == 0 { preferences.removeObject(forKey: Self.pauseKey) }
            schedule()
        }
    }
    var mode: Mode = .waiting { didSet { schedule() } }
    var isSuspended: Bool { !suspended.isEmpty }

    private static let pauseKey = "automaticDisplayPausedUntil"
    private let preferences: UserDefaults
    var pausedUntil: Date? {
        get {
            guard let date = preferences.object(forKey: Self.pauseKey) as? Date else { return nil }
            guard date > Date() else {
                preferences.removeObject(forKey: Self.pauseKey)
                return nil
            }
            return date
        }
        set {
            preferences.set(newValue, forKey: Self.pauseKey)
            schedule()
        }
    }

    private var timer: Timer?
    private var suspended = Set<Notification.Name>()
    private var overlayStart: TimeInterval = 0
    private let sleepEvents: [Notification.Name: Notification.Name] = [
        NSWorkspace.willSleepNotification: NSWorkspace.didWakeNotification,
        NSWorkspace.screensDidSleepNotification: NSWorkspace.screensDidWakeNotification,
        NSWorkspace.sessionDidResignActiveNotification: NSWorkspace.sessionDidBecomeActiveNotification,
    ]

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        super.init()
        let workspace = NSWorkspace.shared.notificationCenter
        for (sleep, wake) in sleepEvents {
            workspace.addObserver(self, selector: #selector(suspend), name: sleep, object: nil)
            workspace.addObserver(self, selector: #selector(resume), name: wake, object: nil)
        }
        // A user can lock the Mac while the display stays awake.
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(suspend), name: Self.lock, object: nil)
        distributed.addObserver(self, selector: #selector(resume), name: Self.unlock, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(clockChanged), name: .NSSystemClockDidChange, object: nil
        )
    }

    private static let lock = Notification.Name("com.apple.screenIsLocked")
    private static let unlock = Notification.Name("com.apple.screenIsUnlocked")

    @objc private func clockChanged() {
        if mode == .waiting { schedule() }
    }

    @objc private func suspend(_ event: Notification) {
        suspended.insert(event.name)
        timer?.invalidate()
        if mode == .overlay { dismiss() }
    }

    @objc private func resume(_ event: Notification) {
        if event.name == Self.unlock {
            suspended.remove(Self.lock)
        } else if let pair = sleepEvents.first(where: { $0.value == event.name }) {
            suspended.remove(pair.key)
        }
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        guard suspended.isEmpty else { return }
        switch mode {
        case .waiting:
            if delay > 0 { checkAfter(max(0.25, pausedUntil?.timeIntervalSinceNow ?? delay)) }
        case .manual:
            break
        case .overlay:
            // A fallback for input outside this screen. Local events dismiss immediately.
            overlayStart = ProcessInfo.processInfo.systemUptime
            checkAfter(0.5)
        }
    }

    private func checkAfter(_ seconds: TimeInterval) {
        let next = Timer(fireAt: Date(timeIntervalSinceNow: seconds), interval: 0,
                         target: self, selector: #selector(check), userInfo: nil, repeats: false)
        next.tolerance = min(0.4, seconds / 10)
        RunLoop.main.add(next, forMode: .default)
        timer = next
    }

    @objc private func check() {
        guard suspended.isEmpty else { return }
        if mode == .waiting, let end = pausedUntil {
            checkAfter(max(0.25, end.timeIntervalSinceNow))
            return
        }
        // kCGAnyInputEventType is a C macro with the value ~0.
        guard let anyInput = CGEventType(rawValue: UInt32.max) else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if mode == .overlay {
            let age = ProcessInfo.processInfo.systemUptime - overlayStart
            if idle + 0.05 < age { dismiss() } else { checkAfter(0.5) }
            return
        }
        let decision = IdlePolicy.decide(
            delay: delay, idle: idle, inhibited: mode != .waiting,
            displayBusy: idle >= delay && Self.displayInUse()
        )
        switch decision {
        case .stop: break
        case .wait(let seconds): checkAfter(seconds)
        case .present: show()
        }
    }

    private static func displayInUse() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              session[kCGSessionOnConsoleKey as String] as? Bool == true,
              session[kCGSessionLoginDoneKey as String] as? Bool == true,
              session["CGSSessionScreenIsLocked"] as? Bool != true else { return true }
        // Honor apps that ask macOS to keep the display awake, e.g. a movie player.
        var info: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&info) == kIOReturnSuccess,
              let values = info?.takeRetainedValue() as? [String: Any] else { return false }
        let key = kIOPMAssertionTypePreventUserIdleDisplaySleep as String
        return (values[key] as? NSNumber)?.boolValue == true
    }
}
