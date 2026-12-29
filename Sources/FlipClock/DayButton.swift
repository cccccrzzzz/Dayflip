import AppKit

/// Owns the day tile independently of any full-screen or idle clock.
@MainActor
final class DayButton: NSObject, NSPopoverDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu: NSMenu
    var sessionIsActive: () -> Bool = { true }

    private let name: String
    private let pasteboard: () -> NSPasteboard
    private let flip = StatusFlip()
    private var dateTimer: Timer?
    private var displayedDay: String?
    private var hoverDelay: Timer?
    private var dismissalDelay: Timer?
    private var card: DateCard?

    init(name: String, pasteboard: @escaping () -> NSPasteboard = { .general }) {
        self.name = name
        self.pasteboard = pasteboard
        menu = NSMenu(title: name)
        super.init()
        connectButton()
        item.button?.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil
        ))
        refresh()
    }

    private func connectButton() {
        item.button?.target = self
        item.button?.action = #selector(pressed)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc private func pressed() {
        hideDateCard()
        guard item.menu == nil else { return }
        if let event = NSApp.currentEvent, Self.isCopyClick(event) {
            copyDate(Date())
        } else {
            openMenu()
        }
    }

    @objc(mouseEntered:) private func entered(_ event: NSEvent) {
        cancelDismissal()
        guard item.menu == nil, card == nil, hoverDelay == nil else { return }
        hoverDelay = Timer.scheduledTimer(timeInterval: 0.32, target: self,
                                          selector: #selector(showDateCard), userInfo: nil, repeats: false)
    }

    @objc(mouseExited:) private func exited(_ event: NSEvent) { scheduleDismissal() }

    private func cancelDismissal() {
        dismissalDelay?.invalidate()
        dismissalDelay = nil
    }

    private func scheduleDismissal() {
        hoverDelay?.invalidate()
        hoverDelay = nil
        guard card != nil else { return }
        // Allow the pointer to cross the popover arrow before entering the calendar.
        cancelDismissal()
        dismissalDelay = Timer.scheduledTimer(timeInterval: 0.18, target: self,
                                              selector: #selector(endHover), userInfo: nil, repeats: false)
    }

    @objc private func endHover() { card?.close() }

    @objc private func showDateCard() {
        hoverDelay = nil
        guard card == nil, item.menu == nil, sessionIsActive(), let button = item.button,
              let window = button.window, window.isVisible else { return }
        // AppKit extends the hit area to the edges of the menu bar. Use
        // exactly the same rect as the tracking area, including that padding.
        let anchor = window.convertToScreen(button.convert(button.visibleRect, to: nil))
        guard !anchor.isEmpty, anchor.insetBy(dx: -0.5, dy: -0.5).contains(NSEvent.mouseLocation) else { return }
        let popover = DateCard(info: MonthCalendar(Date()))
        popover.delegate = self
        popover.calendarView.onEnter = { [weak self] in self?.cancelDismissal() }
        popover.calendarView.onExit = { [weak self] in self?.scheduleDismissal() }
        popover.calendarView.onDismiss = { [weak self] in self?.hideDateCard() }
        popover.show(below: button)
        if popover.isShown { card = popover }
    }

    // Drop callbacks before the fade finishes so an old window cannot cancel
    // a new hover. This also covers a close initiated by AppKit.
    func popoverWillClose(_ notification: Notification) {
        guard let closed = notification.object as? DateCard, closed === card else { return }
        closed.calendarView.onEnter = nil
        closed.calendarView.onExit = nil
        closed.calendarView.onDismiss = nil
        cancelDismissal()
        card = nil
    }

    @objc func hideDateCard() {
        cancelDismissal()
        hoverDelay?.invalidate()
        hoverDelay = nil
        // A click or a switch to the clock should never overlap the popover.
        card?.animates = false
        card?.close()
    }

    static func isCopyClick(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        return event.type == .leftMouseDown && modifiers == .option
    }

    func openMenu() {
        hideDateCard()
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
            button.setAccessibilityLabel("\(name)，\(details)")
            button.setAccessibilityHelp("按住 Option 点按复制日期")
            if card != nil {
                hideDateCard()
                showDateCard()
            }
            if shouldFlip, let previous, sessionIsActive(),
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
