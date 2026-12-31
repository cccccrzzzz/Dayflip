import AppKit

/// NSCursor counts hide/unhide calls. All displays share one balanced pair,
/// even when focus changes and display configuration notifications overlap.
@MainActor
final class ClockCursor: NSObject, NSMenuDelegate {
    var isPresenting = false { didSet { update() } }
    private weak var openMenu: NSMenu?
    private var hidden = false
    private var origin = NSPoint.zero
    private var hiddenSince: TimeInterval = 0
    private let setHidden: (Bool) -> Void
    private var idleCursorPushed = false

    // A nonactivating panel can lose an app-wide hide when the previous app
    // still owns focus. Give the idle surface its own transparent cursor.
    static let idlePointer = NSCursor(
        image: NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in true },
        hotSpot: .zero
    )

    init(setHidden: @escaping (Bool) -> Void = { hidden in
        if hidden { NSCursor.hide() } else { NSCursor.unhide() }
    }) {
        self.setHidden = setHidden
    }

    func beginIdle() {
        guard !idleCursorPushed else { return }
        idleCursorPushed = true
        Self.idlePointer.push()
        // Ordering the key panel can reset the initial cursor on this run-loop turn.
        DispatchQueue.main.async { [weak self] in
            if self?.idleCursorPushed == true { Self.idlePointer.set() }
        }
    }

    func restore() {
        isPresenting = false
        if idleCursorPushed {
            idleCursorPushed = false
            NSCursor.pop()
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        openMenu = menu
        update()
    }

    func menuDidClose(_ menu: NSMenu) {
        guard openMenu === menu else { return }
        openMenu = nil
        update()
    }

    // Use one screen-space origin across displays. Ignore queued moves from
    // the opening click or menu tracking and small trackpad jitter.
    func shouldDismiss(on event: NSEvent) -> Bool {
        guard hidden, event.type == .mouseMoved, event.timestamp >= hiddenSince else { return false }
        let point = NSEvent.mouseLocation
        return hypot(point.x - origin.x, point.y - origin.y) >= 3
            || hypot(event.deltaX, event.deltaY) >= 3
    }

    private func update() {
        let shouldHide = isPresenting && openMenu == nil
        guard hidden != shouldHide else { return }
        hidden = shouldHide
        if hidden {
            origin = NSEvent.mouseLocation
            hiddenSince = ProcessInfo.processInfo.systemUptime
        }
        setHidden(shouldHide)
    }
}
