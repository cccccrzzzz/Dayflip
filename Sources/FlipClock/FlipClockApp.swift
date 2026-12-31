import AppKit

@main
@MainActor
enum DayflipApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = ClockController()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// Full screen is an edge-to-edge face in this Space. Only the windowed
/// mode has a title bar, including while the pointer is at the top edge.
final class ClockWindow: NSWindow {
    static let windowStyle: StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    private var windowedFrame: NSRect?
    var isImmersive: Bool { windowedFrame != nil }
    var onModeChange: (() -> Void)?
    var onPointerMove: ((NSEvent) -> Void)?
    var onCycleStyle: ((_ previous: Bool) -> Void)?
    private(set) var showingDate = false
    var onDateChange: ((_ animate: Bool) -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        isImmersive ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }

    override func toggleFullScreen(_ sender: Any?) {
        if let restored = windowedFrame {
            endDatePreview()
            windowedFrame = nil
            level = .normal
            collectionBehavior = [.fullScreenNone, .moveToActiveSpace]
            styleMask = Self.windowStyle
            hasShadow = true
            isMovable = true
            isMovableByWindowBackground = true
            setFrame(constrainFrameRect(restored, to: screen), display: true)
        } else if let display = screen ?? NSScreen.main {
            windowedFrame = frame
            styleMask = .borderless
            collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
            level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            hasShadow = false
            isMovable = false
            setFrame(display.frame, display: true)
        }
        acceptsMouseMovedEvents = isImmersive
        onModeChange?()
    }

    override func performClose(_ sender: Any?) {
        if isImmersive { close() } else { super.performClose(sender) }
    }

    func endDatePreview(animate: Bool = false) {
        guard showingDate else { return }
        showingDate = false
        onDateChange?(animate)
    }

    override func sendEvent(_ event: NSEvent) {
        if isImmersive, event.type == .mouseMoved {
            onPointerMove?(event)
            return
        }
        if event.type == .keyDown, event.keyCode == 123 || event.keyCode == 124,
           event.modifierFlags.intersection([.option, .command, .control, .shift]).isEmpty {
            if !event.isARepeat { onCycleStyle?(event.keyCode == 123) }
            return
        }
        if event.type == .keyUp, event.keyCode == 49, showingDate {
            endDatePreview(animate: true)
            return
        }
        if event.type == .keyDown, event.keyCode == 49, isImmersive,
           event.modifierFlags.intersection([.option, .command, .control, .shift]).isEmpty {
            if !event.isARepeat && !showingDate {
                showingDate = true
                onDateChange?(true)
            }
            return
        }
        if event.type == .keyDown, event.keyCode == 53, isImmersive {
            if !event.isARepeat { close() }
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
final class ClockController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Dayflip"
    private var window: ClockWindow?
    private var previousApp: NSRunningApplication?
    private var panels: [Int: ScreenPanel] = [:]
    private var primaryDisplay: Int?
    private var clocks: [ClockView] {
        var faces = panels.values.compactMap { $0.contentView as? ClockView }
        if let clock = window?.contentView as? ClockView { faces.append(clock) }
        return faces
    }
    private let monitor = IdleMonitor()
    private let zoomControls = NSHashTable<ZoomMenuView>.weakObjects()
    private lazy var dayButton = DayButton(name: appName)
    private static let durations = [0, 1, 2, 3, 5, 10, 15, 30]
    private var idleMinutes = 5
    private var zoom = 0
    private var minuteTimer: Timer?
    private var dateRequest: Task<Void, Never>?
    private let cursor = ClockCursor()
    private let defaults = UserDefaults.standard
    private var use24Hour = true
    private var nightDimming = true
    private var style = ClockStyle.classic

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["use24Hour": true, "idleMinutes": 5, "nightDimming": true])
        use24Hour = defaults.bool(forKey: "use24Hour")
        nightDimming = defaults.bool(forKey: "nightDimming")
        style = ClockStyle(preference: defaults.string(forKey: "clockStyle"))
        let range = ClockView.zoomRange
        zoom = min(range.upperBound, max(range.lowerBound, defaults.integer(forKey: "zoom")))
        let stored = defaults.integer(forKey: "idleMinutes")
        idleMinutes = Self.durations.contains(stored) ? stored : 5
        installMenus()
        dayButton.sessionIsActive = { [weak self] in self?.monitor.isSuspended == false }
        monitor.show = { [weak self] in self?.showOverlay() }
        monitor.dismiss = { [weak self] in self?.dismissOverlay() }
        monitor.delay = TimeInterval(idleMinutes * 60)

        let center = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            center.addObserver(self, selector: #selector(resync), name: name, object: nil)
        }
        center.addObserver(self, selector: #selector(screensChanged),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(resync), name: name, object: nil
            )
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(resetPreview), name: name, object: nil
            )
        }
        if CommandLine.arguments.contains("--windowed") { openManual(fullScreen: false) }
        if CommandLine.arguments.contains("--fullscreen") { openManual(fullScreen: true) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window {
            window.makeKeyAndOrderFront(nil)
        } else if panels.isEmpty {
            // Finish handling the reopen request before menu tracking starts.
            DispatchQueue.main.async { [weak self] in
                self?.dayButton.openMenu()
            }
        }
        return false
    }

    private func makeClock(size: NSSize, manual: Bool) -> ClockView {
        let face = ClockView(frame: NSRect(origin: .zero, size: size))
        face.style = style
        face.zoom = zoom
        if manual {
            face.menu = makeDisplayMenu()
            face.menu?.delegate = cursor
        }
        return face
    }

    private func showOverlay() {
        guard window == nil, panels.isEmpty else { return }
        dayButton.hideDateCard()
        monitor.mode = .overlay
        syncScreens(NSScreen.screens)
    }

    private func dismissOverlay() {
        guard monitor.mode == .overlay else { return }
        clearPanels()
        stopClock()
        monitor.mode = .waiting
    }

    private func removePanel(_ id: Int) {
        guard let panel = panels.removeValue(forKey: id) else { return }
        (panel.contentView as? ClockView)?.endManualSession()
        panel.delegate = nil
        panel.orderOut(nil)
        panel.close()
    }

    private func clearPanels() {
        primaryDisplay = nil
        for id in Array(panels.keys) { removePanel(id) }
    }

    @objc private func screensChanged() {
        dayButton.hideDateCard()
        syncScreens(NSScreen.screens)
    }

    private func manualModeChanged() {
        guard let window else { return }
        if window.isImmersive {
            primaryDisplay = window.screen?.clockDisplayID
            syncScreens(NSScreen.screens)
        } else {
            clearPanels()
            (window.contentView as? ClockView)?.endManualSession()
            NSApp.setActivationPolicy(.regular)
        }
        updatePresentation()
    }

    // Reuse the keyboard window even if its display is disconnected. A desktop mirrored
    // to two physical displays needs only one face at that logical position.
    private func syncScreens(_ screens: [NSScreen]) {
        let idle = monitor.mode == .overlay
        guard idle || window?.isImmersive == true else { return }
        guard let layout = ClockScreens(screens, keeping: primaryDisplay, pointer: NSEvent.mouseLocation) else {
            if idle { dismissOverlay() } else { window?.close() }
            return
        }
        let primary = layout.primary
        primaryDisplay = primary.clockDisplayID
        let targets = idle ? layout.all : layout.companions
        let remaining = Set(targets.map(\.clockDisplayID))
        for id in Array(panels.keys) where !remaining.contains(id) { removePanel(id) }

        if let window, window.frame != primary.frame {
            window.setFrame(primary.frame, display: false)
        }
        for screen in targets {
            let id = screen.clockDisplayID
            if let panel = panels[id] {
                if panel.frame != screen.frame { panel.setFrame(screen.frame, display: false) }
                continue
            }
            let face = makeClock(size: screen.frame.size, manual: !idle)
            let panel = ScreenPanel(screen: screen, clock: face, role: idle ? .idle : .companion)
            panel.onDismiss = { [weak self] in self?.dismissOverlay() }
            panel.onPointerMove = window?.onPointerMove
            panel.onToggleWindow = { [weak self] in self?.window?.toggleFullScreen(nil) }
            if idle { panel.delegate = self }
            panels[id] = panel
        }
        refresh(animate: false)
        for (id, panel) in panels where id != primary.clockDisplayID && !panel.isVisible {
            panel.orderFrontRegardless()
        }
        if idle, let key = panels[primary.clockDisplayID], !key.isKeyWindow {
            key.makeKeyAndOrderFront(nil)
        }
        if idle, monitor.mode == .overlay { cursor.beginIdle() }
    }

    private func stopClock() {
        dateRequest?.cancel()
        dateRequest = nil
        minuteTimer?.invalidate()
        minuteTimer = nil
        cursor.restore()
    }

    @objc private func showManual() { openManual(fullScreen: true) }

    private func openManual(fullScreen: Bool) {
        dayButton.hideDateCard()
        dismissOverlay()
        if let window {
            if fullScreen && !window.isImmersive { window.toggleFullScreen(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        monitor.mode = .manual
        previousApp = NSWorkspace.shared.frontmostApplication
        if !fullScreen { NSApp.setActivationPolicy(.regular) }
        let clock = makeClock(size: NSSize(width: 960, height: 600), manual: true)
        let window = ClockWindow(
            contentRect: clock.frame,
            styleMask: ClockWindow.windowStyle,
            backing: .buffered, defer: false
        )
        self.window = window
        window.onPointerMove = { [weak window, weak cursor] event in
            guard let window, window.isImmersive, cursor?.shouldDismiss(on: event) == true else { return }
            window.close()
        }
        window.onDateChange = { [weak self] animate in self?.changeDate(animate: animate) }
        window.onModeChange = { [weak self] in self?.manualModeChanged() }
        window.onCycleStyle = { [weak self] previous in
            guard let self else { return }
            self.setStyle(self.style.neighbor(previous: previous))
        }
        window.title = appName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.fullScreenNone, .moveToActiveSpace]
        window.contentMinSize = NSSize(width: 320, height: 180)
        window.contentView = clock
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.center()
        if fullScreen {
            if let display = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
                window.setFrameOrigin(NSPoint(x: display.frame.midX - window.frame.width / 2,
                                              y: display.frame.midY - window.frame.height / 2))
            }
            window.toggleFullScreen(nil)
        } else {
            refresh(animate: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        (window.contentView as? ClockView)?.endManualSession()
        self.window = nil
        clearPanels()
        updatePresentation()
        stopClock()
        if NSApp.activationPolicy() != .accessory { NSApp.setActivationPolicy(.accessory) }
        monitor.mode = .waiting
        // A menu-bar app can remain active with no windows. Return keyboard focus on Esc,
        // but never take it back from an app the user has just switched to.
        if NSApp.isActive, let previousApp, !previousApp.isTerminated,
           previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            if #available(macOS 14.0, *) { NSApp.yieldActivation(to: previousApp) }
            previousApp.activate(options: [])
        }
        previousApp = nil
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard window != nil else { return }
        resync()
        updatePresentation()
    }

    func applicationDidResignActive(_ notification: Notification) {
        // Do not leave a high-level clock covering other apps after a deliberate app switch.
        if let window, window.isImmersive { window.close() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        cursor.restore()
    }

    @objc private func resync() {
        dayButton.refresh()
        refresh(animate: false)
    }

    @objc private func resetPreview() {
        dayButton.hideDateCard()
        window?.endDatePreview()
    }

    @objc private func tick() {
        refresh(animate: clocks.contains { $0.window?.occlusionState.contains(.visible) == true })
    }

    private func changeDate(animate: Bool) {
        dateRequest?.cancel()
        dateRequest = nil
        guard let window else { return }
        let faces = clocks
        guard faces.contains(where: { $0.isShowingDate != window.showingDate }) else { return }
        // A key can arrive immediately after a style or size change. Wait off the
        // event path for the whole group, cancelling obsolete requests on key-up.
        let jobs = faces.flatMap(\.preparations)
        if animate, !jobs.isEmpty {
            dateRequest = Task { [weak self] in
                for job in jobs {
                    await job.value
                    if Task.isCancelled { return }
                }
                self?.dateRequest = nil
                self?.changeDate(animate: true)
            }
            return
        }
        refresh(animate: animate)
    }

    private func refresh(animate: Bool) {
        let faces = clocks
        guard !faces.isEmpty else { return }
        let now = Date()
        let nextMinute = ClockReading.nextMinute(after: now)
        if minuteTimer?.isValid != true || minuteTimer?.fireDate != nextMinute {
            minuteTimer?.invalidate()
            let timer = Timer(fireAt: nextMinute, interval: 0, target: self,
                              selector: #selector(tick), userInfo: nil, repeats: false)
            RunLoop.main.add(timer, forMode: .common)
            minuteTimer = timer
        }
        let reading = ClockReading(date: now, use24Hour: use24Hour)
        let date = window?.showingDate == true ? now : nil
        let dimmed = nightDimming && StatusDate.isNight(at: now)
        let start = CACurrentMediaTime()
        for face in faces {
            face.display(reading, animate: animate, previewDate: date, dimmed: dimmed,
                         prepareDate: window?.isImmersive == true ? now : nil, at: start)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        updatePresentation()
    }

    private func updatePresentation() {
        // These options are scoped to Dayflip while it is the active app.
        let immersive = window?.isImmersive == true
        NSApp.presentationOptions = immersive ? [.hideDock, .hideMenuBar] : []
        cursor.isPresenting = immersive && window?.isKeyWindow == true && NSApp.isActive
    }

    func windowDidResignKey(_ notification: Notification) {
        if let panel = notification.object as? ScreenPanel {
            if panels.values.contains(where: { $0 === panel }) { dismissOverlay() }
            return
        }
        guard notification.object as? NSWindow === window else { return }
        resetPreview()
        cursor.isPresenting = false
    }

    private func addStyleMenu(to menu: NSMenu) {
        let styles = NSMenu(title: "时钟样式")
        for style in ClockStyle.allCases {
            let item = styles.addItem(withTitle: style.title, action: #selector(chooseStyle(_:)),
                                      keyEquivalent: "")
            item.representedObject = style.rawValue
            item.target = self
        }
        menu.addItem(withTitle: styles.title, action: nil, keyEquivalent: "").submenu = styles
    }

    private func addZoomControl(to menu: NSMenu) {
        let control = ZoomMenuView(zoom: zoom) { [weak self] value, dragging in
            self?.setZoom(value, dragging: dragging)
        }
        zoomControls.add(control)
        menu.addItem(withTitle: "时钟大小", action: nil, keyEquivalent: "").view = control
    }

    // NSMenu.copy() archives custom views. Each display needs a fresh slider
    // with its own tracking state and a connection to the same controller.
    private func makeDisplayMenu() -> NSMenu {
        let view = NSMenu(title: "显示")
        func add(_ title: String, _ action: Selector, _ key: String) {
            let item = view.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = []
            item.target = self
        }
        addStyleMenu(to: view)
        add("24 小时制", #selector(toggleFormat), "h")
        add("夜间调暗（22:00–07:00）", #selector(toggleNightDimming), "")
        view.addItem(.separator())
        addZoomControl(to: view)
        view.addItem(.separator())
        add("进入全屏", #selector(toggleFullScreen), "f")
        let tip = NSMenuItem(title: "← → 切换样式 · 全屏按住空格看日期", action: nil, keyEquivalent: "")
        tip.isEnabled = false
        view.addItem(tip)
        view.addItem(withTitle: "关闭窗口", action: #selector(closeManual), keyEquivalent: "w").target = self
        return view
    }

    private func installMenus() {
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle: appName, action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "隐藏 \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let view = makeDisplayMenu()
        bar.addItem(withTitle: "显示", action: nil, keyEquivalent: "").submenu = view
        for (title, action, key) in [("放大", #selector(zoomIn), "="), ("缩小", #selector(zoomOut), "-"),
                                     ("恢复默认大小", #selector(resetZoom), "0")] {
            let shortcut = view.addItem(withTitle: title, action: action, keyEquivalent: key)
            shortcut.target = self
            shortcut.keyEquivalentModifierMask = []
            shortcut.isHidden = true
            shortcut.allowsKeyEquivalentWhenHidden = true
        }
        NSApp.mainMenu = bar
        let menu = dayButton.menu
        func command(_ title: String, _ action: Selector) {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        command("打开全屏时钟", #selector(showManual))
        addStyleMenu(to: menu)
        menu.addItem(.separator())
        let times = NSMenu(title: "空闲后显示")
        for minutes in Self.durations {
            let title = minutes == 0 ? "从不" : "\(minutes) 分钟"
            let item = times.addItem(withTitle: title, action: #selector(changeDelay(_:)), keyEquivalent: "")
            item.tag = minutes
            item.target = self
        }
        menu.addItem(withTitle: "空闲后显示", action: nil, keyEquivalent: "").submenu = times
        command("暂停自动显示 1 小时", #selector(togglePause))
        menu.addItem(.separator())
        command("24 小时制", #selector(toggleFormat))
        command("夜间调暗（22:00–07:00）", #selector(toggleNightDimming))
        menu.addItem(.separator())
        addZoomControl(to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 \(appName)", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q").target = NSApp
    }

    @objc private func changeDelay(_ item: NSMenuItem) {
        guard Self.durations.contains(item.tag) else { return }
        idleMinutes = item.tag
        defaults.set(idleMinutes, forKey: "idleMinutes")
        monitor.delay = TimeInterval(idleMinutes * 60)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(chooseStyle(_:)):
            menuItem.state = menuItem.representedObject as? String == style.rawValue ? .on : .off
        case #selector(togglePause):
            if let end = monitor.pausedUntil {
                let time = ClockReading(date: end, use24Hour: use24Hour).accessibilityText
                menuItem.title = "恢复自动显示（原定 \(time)）"
            } else {
                menuItem.title = "暂停自动显示 1 小时"
            }
            return idleMinutes > 0
        case #selector(toggleNightDimming):
            menuItem.state = nightDimming ? .on : .off
        case #selector(changeDelay(_:)):
            menuItem.state = menuItem.tag == idleMinutes ? .on : .off
        case #selector(toggleFormat):
            menuItem.state = use24Hour ? .on : .off
        case #selector(toggleFullScreen):
            menuItem.title = window?.isImmersive == true ? "切换到窗口模式" : "进入全屏"
            return window != nil
        case #selector(closeManual):
            return window != nil
        case #selector(zoomIn):
            return zoom < ClockView.zoomRange.upperBound
        case #selector(zoomOut):
            return zoom > ClockView.zoomRange.lowerBound
        case #selector(resetZoom):
            return zoom != 0
        default: break
        }
        return true
    }

    @objc private func chooseStyle(_ item: NSMenuItem) {
        guard let value = item.representedObject as? String, let choice = ClockStyle(rawValue: value) else { return }
        setStyle(choice)
    }

    private func setStyle(_ choice: ClockStyle) {
        guard choice != style else { return }
        style = choice
        defaults.set(choice.rawValue, forKey: "clockStyle")
        for face in clocks { face.style = choice }
    }

    @objc private func toggleFormat() {
        use24Hour.toggle()
        defaults.set(use24Hour, forKey: "use24Hour")
        refresh(animate: false)
    }

    @objc private func togglePause() {
        guard idleMinutes > 0 else { return }
        monitor.pausedUntil = monitor.pausedUntil == nil ? Date(timeIntervalSinceNow: 3600) : nil
    }

    @objc private func toggleNightDimming() {
        nightDimming.toggle()
        defaults.set(nightDimming, forKey: "nightDimming")
        refresh(animate: false)
    }

    @objc private func toggleFullScreen() { window?.toggleFullScreen(nil) }
    @objc private func closeManual() { window?.close() }
    @objc private func zoomIn() { setZoom(zoom + 1) }
    @objc private func zoomOut() { setZoom(zoom - 1) }
    @objc private func resetZoom() { setZoom(0) }

    private func setZoom(_ zoom: Int, dragging: Bool = false) {
        guard ClockView.zoomRange.contains(zoom) else { return }
        if self.zoom == zoom && dragging { return }
        self.zoom = zoom
        for control in zoomControls.allObjects { control.update(zoom: zoom) }
        for face in clocks { face.applyZoom(zoom, dragging: dragging) }
        if !dragging, defaults.integer(forKey: "zoom") != zoom {
            defaults.set(zoom, forKey: "zoom")
        }
    }
}
