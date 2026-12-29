import AppKit

/// Owns the day tile independently of any full-screen or idle clock.
@MainActor
final class DayButton: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu: NSMenu
    var canAnimate: () -> Bool = { true }

    private let name: String
    private let pasteboard: () -> NSPasteboard
    private let flip = StatusFlip()
    private var dateTimer: Timer?
    private var displayedDay: String?

    init(name: String, pasteboard: @escaping () -> NSPasteboard = { .general }) {
        self.name = name
        self.pasteboard = pasteboard
        menu = NSMenu(title: name)
        super.init()
        connectButton()
        refresh()
    }

    private func connectButton() {
        item.button?.target = self
        item.button?.action = #selector(pressed)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc private func pressed() {
        guard item.menu == nil else { return }
        if let event = NSApp.currentEvent, Self.isCopyClick(event) {
            copyDate(Date())
        } else {
            openMenu()
        }
    }

    static func isCopyClick(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        return event.type == .leftMouseDown && modifiers == .option
    }

    func openMenu() {
        // Attaching a menu permanently would prevent Option-click reaching the action.
        guard item.menu == nil else { return }
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
        connectButton()
    }

    func copyDate(_ date: Date) {
        let board = pasteboard()
        board.clearContents()
        if board.setString(StatusDate.copyText(for: date), forType: .string),
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Quiet visual confirmation, without notifications or a background timer.
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.32
            pulse.toValue = 1
            pulse.duration = 0.25
            item.button?.layer?.add(pulse, forKey: "copied")
        }
    }

    func refresh() {
        update(at: Date(), boundary: nil)
    }

    @objc private func midnight(_ timer: Timer) {
        update(at: Date(), boundary: timer.userInfo as? Date)
    }

    private func update(at now: Date, boundary: Date?) {
        let day = StatusDate.dayNumber(for: now)
        let details = StatusDate.details(for: now)
        let shouldFlip = Self.crossedMidnight(at: now, scheduled: boundary, previousDay: displayedDay)
        flip.cancel()
        if let button = item.button {
            let previous = button.image
            let next = StatusIcon.make(dayNumber: day)
            button.image = next
            button.toolTip = "\(name) · \(details)\n⌥ 点按复制日期"
            button.setAccessibilityLabel("\(name)，\(details)")
            if shouldFlip, let previous, canAnimate(),
               !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                flip.play(on: button, from: previous, to: next)
            }
        }
        displayedDay = day

        dateTimer?.invalidate()
        let nextMidnight = StatusDate.nextUpdate(after: now)
        let timer = Timer(
            fireAt: nextMidnight, interval: 0, target: self, selector: #selector(midnight(_:)),
            userInfo: nextMidnight, repeats: false
        )
        RunLoop.main.add(timer, forMode: .common)
        dateTimer = timer
    }

    static func crossedMidnight(at now: Date, scheduled: Date?, previousDay: String?,
                                timeZone: TimeZone = .autoupdatingCurrent) -> Bool {
        guard let scheduled, let previousDay,
              (0..<5).contains(now.timeIntervalSince(scheduled)) else { return false }
        let before = scheduled.addingTimeInterval(-1)
        return StatusDate.nextUpdate(after: before, timeZone: timeZone) == scheduled
            && StatusDate.dayNumber(for: before, timeZone: timeZone) == previousDay
            && StatusDate.dayNumber(for: now, timeZone: timeZone) != previousDay
    }
}
