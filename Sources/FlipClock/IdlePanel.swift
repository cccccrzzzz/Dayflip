import AppKit

/// A temporary clock in the current Space, without switching the frontmost app.
@MainActor
final class IdlePanel: NSPanel {
    var onDismiss: (() -> Void)?
    private let originalPointer = NSEvent.mouseLocation
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(screen: NSScreen, clock: ClockView) {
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
        setFrame(screen.frame, display: false)
    }

    override func sendEvent(_ event: NSEvent) {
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
