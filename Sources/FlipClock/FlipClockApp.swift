import AppKit

@main
@MainActor
enum FlipClockApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = ClockController()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// Route Escape before the first responder tries to cancel editing.
private final class ClockWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, styleMask.contains(.fullScreen) {
            if !event.isARepeat { toggleFullScreen(nil) }
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
final class ClockController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let clock = ClockView(frame: NSRect(x: 0, y: 0, width: 960, height: 600))
    private var window: NSWindow!
    private var minuteTimer: Timer?
    private var cursorTimer: Timer?
    private let defaults = UserDefaults.standard
    private var use24Hour = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["use24Hour": true])
        use24Hour = defaults.bool(forKey: "use24Hour")
        let range = ClockView.zoomRange
        clock.zoom = min(range.upperBound, max(range.lowerBound, defaults.integer(forKey: "zoom")))
        window = ClockWindow(
            contentRect: clock.frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "翻页时钟"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentMinSize = NSSize(width: 320, height: 180)
        window.contentView = clock
        window.isMovableByWindowBackground = true
        window.acceptsMouseMovedEvents = true
        window.delegate = self
        window.center()
        installMenus()

        let center = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            center.addObserver(self, selector: #selector(resync), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(resync), name: NSWorkspace.didWakeNotification, object: nil
        )
        refresh(animate: false)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if !CommandLine.arguments.contains("--windowed") {
            window.toggleFullScreen(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard window != nil else { return }
        resync()
        scheduleCursorHide()
    }

    @objc private func resync() {
        refresh(animate: false)
    }

    @objc private func tick() {
        refresh(animate: window.occlusionState.contains(.visible))
    }

    private func refresh(animate: Bool) {
        let now = Date()
        minuteTimer?.invalidate()
        let timer = Timer(
            fireAt: ClockReading.nextMinute(after: now), interval: 0,
            target: self, selector: #selector(tick), userInfo: nil, repeats: false
        )
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
        clock.display(ClockReading(date: now, use24Hour: use24Hour), animate: animate)
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        scheduleCursorHide()
    }

    func windowWillExitFullScreen(_ notification: Notification) {
        cursorTimer?.invalidate()
        NSCursor.setHiddenUntilMouseMoves(false)
    }

    func windowDidResignKey(_ notification: Notification) {
        cursorTimer?.invalidate()
        NSCursor.setHiddenUntilMouseMoves(false)
    }

    private func scheduleCursorHide() {
        guard window.isKeyWindow, window.styleMask.contains(.fullScreen) else { return }
        if let cursorTimer, cursorTimer.isValid {
            cursorTimer.fireDate = Date(timeIntervalSinceNow: 2)
            return
        }
        cursorTimer = Timer.scheduledTimer(
            timeInterval: 2, target: self, selector: #selector(hideCursor), userInfo: nil, repeats: false
        )
    }

    @objc private func hideCursor() {
        guard window.isKeyWindow, window.styleMask.contains(.fullScreen) else { return }
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    private func installMenus() {
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle: "翻页时钟", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "隐藏翻页时钟", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出翻页时钟", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let view = NSMenu(title: "显示")
        bar.addItem(withTitle: "显示", action: nil, keyEquivalent: "").submenu = view
        func add(_ title: String, _ action: Selector, _ key: String) {
            let item = view.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = []
            item.target = self
        }
        add("24 小时制", #selector(toggleFormat), "h")
        view.addItem(.separator())
        add("放大", #selector(zoomIn), "=")
        add("缩小", #selector(zoomOut), "-")
        add("恢复默认大小", #selector(resetZoom), "0")
        view.addItem(.separator())
        add("进入全屏", #selector(toggleFullScreen), "f")
        view.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
        clock.menu = view.copy() as? NSMenu
        clock.onMouseMoved = { [weak self] in self?.scheduleCursorHide() }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleFormat):
            menuItem.state = use24Hour ? .on : .off
        case #selector(toggleFullScreen):
            menuItem.title = window.styleMask.contains(.fullScreen) ? "退出全屏" : "进入全屏"
        case #selector(zoomIn):
            return clock.zoom < ClockView.zoomRange.upperBound
        case #selector(zoomOut):
            return clock.zoom > ClockView.zoomRange.lowerBound
        case #selector(resetZoom):
            return clock.zoom != 0
        default: break
        }
        return true
    }

    @objc private func toggleFormat() {
        use24Hour.toggle()
        defaults.set(use24Hour, forKey: "use24Hour")
        resync()
    }

    @objc private func toggleFullScreen() { window.toggleFullScreen(nil) }
    @objc private func zoomIn() { setZoom(clock.zoom + 1) }
    @objc private func zoomOut() { setZoom(clock.zoom - 1) }
    @objc private func resetZoom() { setZoom(0) }

    private func setZoom(_ zoom: Int) {
        guard ClockView.zoomRange.contains(zoom) else { return }
        clock.zoom = zoom
        defaults.set(zoom, forKey: "zoom")
    }
}
