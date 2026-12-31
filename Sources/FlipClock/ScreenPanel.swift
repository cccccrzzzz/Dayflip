import AppKit

extension NSScreen {
    /// The system may replace NSScreen objects when the display arrangement changes.
    var clockDisplayID: Int {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue
            ?? ObjectIdentifier(self).hashValue
    }
}

/// Match windows to logical displays, including when macOS replaces the key display.
@MainActor
struct ClockScreens {
    let primary: NSScreen
    let all: [NSScreen]
    var companions: [NSScreen] { all.filter { $0.clockDisplayID != primary.clockDisplayID } }

    init?(_ screens: [NSScreen], keeping displayID: Int?, pointer: NSPoint) {
        var displays = [NSScreen]()
        for screen in screens where !displays.contains(where: { $0.frame == screen.frame }) {
            displays.append(screen)
        }
        guard let selected = displays.first(where: { $0.clockDisplayID == displayID })
                ?? displays.first(where: { $0.frame.contains(pointer) })
                ?? displays.first else { return nil }
        primary = selected
        all = displays
    }
}

/// Idle clocks never activate Dayflip. In manual mode only ClockWindow owns keyboard focus.
@MainActor
final class ScreenPanel: NSPanel {
    enum Role { case idle, companion }
    let role: Role
    var onDismiss: (() -> Void)?
    var onPointerMove: ((NSEvent) -> Void)?
    var onToggleWindow: (() -> Void)?
    private let originalPointer = NSEvent.mouseLocation
    override var canBecomeKey: Bool { role == .idle }
    override var canBecomeMain: Bool { false }

    init(screen: NSScreen, clock: ClockView, role: Role) {
        self.role = role
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        hasShadow = false
        backgroundColor = .black
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        animationBehavior = .none
        isMovable = false
        acceptsMouseMovedEvents = true
        contentView = clock
        if role == .idle {
            clock.addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.cursorUpdate, .activeAlways, .inVisibleRect],
                owner: self, userInfo: nil
            ))
        }
        setFrame(screen.frame, display: false)
    }

    override func cursorUpdate(with event: NSEvent) {
        if role == .idle, isVisible { ClockCursor.idlePointer.set() }
        else { super.cursorUpdate(with: event) }
    }

    override func toggleFullScreen(_ sender: Any?) {
        onToggleWindow?()
    }

    override func sendEvent(_ event: NSEvent) {
        guard role == .idle else {
            if event.type == .mouseMoved {
                onPointerMove?(event)
                return
            }
            super.sendEvent(event)
            return
        }
        switch event.type {
        case .mouseMoved:
            // AppKit can synthesize a stationary move on the first order-front.
            if NSEvent.mouseLocation != originalPointer || event.deltaX != 0 || event.deltaY != 0 {
                onDismiss?()
            }
        case .keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
             .scrollWheel, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
             .beginGesture, .magnify, .rotate, .swipe:
            onDismiss?()
        default:
            super.sendEvent(event)
        }
    }
}
