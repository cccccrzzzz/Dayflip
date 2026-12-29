import AppKit

/// A nonactivating panel that lives only while the calendar is in use.
@MainActor
final class DateCard: NSPanel {
    let calendarView: DateCardView
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(info: MonthCalendar, anchor: NSRect, screen: NSScreen) {
        calendarView = DateCardView(info: info)
        // On a notched display the button can be shorter than the menu bar.
        let bar = anchor.union(NSRect(x: anchor.minX, y: screen.visibleFrame.maxY,
                                      width: anchor.width, height: 1))
        let frame = Self.placement(size: calendarView.frame.size, below: bar, within: screen.frame)
        super.init(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        acceptsMouseMovedEvents = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.transient, .fullScreenAuxiliary, .ignoresCycle, .canJoinAllSpaces]
        animationBehavior = .none
        contentView = Self.material(around: calendarView)
        setFrame(frame, display: false)
    }

    // Keep the system material alive while the small, transparent date layer
    // changes. AppKit handles the backdrop, including Reduce Transparency.
    private static func material(around calendar: DateCardView) -> NSView {
        let radius = DateCardView.radius
        calendar.autoresizingMask = [.width, .height]
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: calendar.bounds)
            glass.style = .regular
            glass.cornerRadius = radius
            glass.contentView = calendar
            return glass
        }
        #endif
        let blur = NSVisualEffectView(frame: calendar.bounds)
        blur.material = .popover
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerCurve = .continuous
        blur.layer?.cornerRadius = radius
        blur.layer?.masksToBounds = true
        blur.addSubview(calendar)
        return blur
    }

    static func placement(size: NSSize, below button: NSRect, within screen: NSRect) -> NSRect {
        let x = min(max(screen.minX + 8, (button.midX - size.width / 2).rounded()),
                    screen.maxX - size.width - 8)
        return NSRect(origin: NSPoint(x: x, y: button.minY - size.height - 6), size: size)
    }
}

@MainActor
final class DateCardView: NSView {
    static let radius: CGFloat = 26
    let info: MonthCalendar
    private(set) var hoveredDay: Int?
    private(set) var lunarText: String
    private let lens = CAGradientLayer()
    private let underline = CALayer()
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    var onDismiss: (() -> Void)?

    private static let columnWidth: CGFloat = 36
    private static let rowHeight: CGFloat = 34
    private static let firstRow: CGFloat = 94
    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    init(info: MonthCalendar) {
        self.info = info
        lunarText = info.lunarDate
        let height = 90 + CGFloat(info.rowCount) * Self.rowHeight
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: height))
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = Self.radius
        layer?.masksToBounds = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        lens.bounds = CGRect(x: 0, y: 0, width: 31, height: 31)
        lens.cornerRadius = lens.bounds.width / 2
        lens.startPoint = CGPoint(x: 0.35, y: 1)
        lens.endPoint = CGPoint(x: 0.65, y: 0)
        lens.isHidden = true
        underline.frame = CGRect(x: 9.5, y: 3, width: 12, height: 2)
        underline.cornerRadius = 1
        lens.addSublayer(underline)
        layer?.addSublayer(lens)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved],
            owner: self, userInfo: nil
        ))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("\(info.year)年\(info.month)月\(info.today)日，农历\(info.lunarDate)")
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(contrastChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func columnX(_ column: Int) -> CGFloat {
        bounds.midX + CGFloat(column - 3) * Self.columnWidth
    }

    func center(for day: Int) -> NSPoint {
        NSPoint(x: columnX(info.column(for: day)),
                y: bounds.height - Self.firstRow - CGFloat(info.row(for: day)) * Self.rowHeight)
    }

    func day(at point: NSPoint) -> Int? {
        let column = Int(((point.x - columnX(0)) / Self.columnWidth).rounded())
        let row = Int(((bounds.height - point.y - Self.firstRow) / Self.rowHeight).rounded())
        guard (0..<7).contains(column), (0..<info.rowCount).contains(row) else { return nil }
        let day = row * 7 + column + 1 - info.firstColumn
        return day > 0 && day <= info.dayCount ? day : nil
    }

    private func highlight(_ day: Int?) {
        guard day != hoveredDay else { return }
        hoveredDay = day
        lunarText = day.map { info.lunarDate(for: $0) } ?? info.lunarDate
        needsDisplay = true

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let start = lens.presentation()?.position ?? lens.position
        lens.removeAnimation(forKey: "glide")
        guard let day, day != info.today else {
            lens.isHidden = true
            return
        }
        let end = center(for: day)
        // Avoid sweeping across unrelated dates on a jump or a week wrap.
        if !lens.isHidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           hypot(start.x - end.x, start.y - end.y) < 2 * Self.columnWidth {
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = start
            move.toValue = end
            move.duration = 0.14
            move.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.3, 1)
            lens.add(move, forKey: "glide")
        }
        lens.position = end
        lens.isHidden = false
    }

    override func mouseEntered(with event: NSEvent) {
        onEnter?()
        mouseMoved(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        highlight(day(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        highlight(nil)
        onExit?()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onDismiss?() }

    override var wantsUpdateLayer: Bool { true }

    private var usesDarkGlass: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private var accent: NSColor {
        usesDarkGlass ? NSColor(srgbRed: 1, green: 0.46, blue: 0.43, alpha: 1)
                      : NSColor(srgbRed: 0.79, green: 0.075, blue: 0.105, alpha: 1)
    }

    override func updateLayer() {
        let scale = window?.backingScaleFactor ?? 1
        // Preserve contrast where dark glass crosses a bright background (and vice versa).
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let tone = usesDarkGlass ? NSColor.black : NSColor.white
        let opacity: CGFloat = usesDarkGlass ? 0.29 : 0.24
        layer?.backgroundColor = tone.withAlphaComponent(highContrast ? 0.5 : opacity).cgColor
        layer?.borderColor = NSColor.white.withAlphaComponent(usesDarkGlass ? 0.24 : 0.55).cgColor
        layer?.borderWidth = 1 / scale
        lens.colors = usesDarkGlass
            ? [NSColor.white.withAlphaComponent(0.23).cgColor, NSColor.white.withAlphaComponent(0.06).cgColor]
            : [NSColor.white.withAlphaComponent(0.32).cgColor, NSColor.black.withAlphaComponent(0.065).cgColor]
        lens.borderWidth = 1 / scale
        lens.borderColor = NSColor.white.withAlphaComponent(usesDarkGlass ? 0.32 : 0.68).cgColor
        underline.backgroundColor = accent.cgColor
        layer?.contentsScale = scale
        layer?.contents = image(scale: scale)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    @objc private func contrastChanged() { needsDisplay = true }

    func image(scale: CGFloat) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        effectiveAppearance.performAsCurrentDrawingAppearance { drawCalendar() }
        return context.makeImage()
    }

    private func drawCalendar() {
        let dark = usesDarkGlass
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let ink = dark ? NSColor.white : NSColor.black
        let primary = ink.withAlphaComponent(highContrast ? 1 : 0.93)
        let secondary = ink.withAlphaComponent(highContrast ? 0.87 : 0.69)
        let title = NSFont.systemFont(ofSize: 20, weight: .bold)
        let lunar = NSFont.systemFont(ofSize: 13.5, weight: .medium)
        let weekday = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        let number = NSFont.systemFont(ofSize: 15.5, weight: .medium)
        let today = NSFont.systemFont(ofSize: 15.5, weight: .bold)

        func label(_ value: String, _ font: NSFont, _ color: NSColor, at point: NSPoint,
                   alignment: NSTextAlignment = .center) {
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let string = value as NSString
            let size = string.size(withAttributes: attributes)
            let x = alignment == .left ? point.x : point.x - size.width * (alignment == .right ? 1 : 0.5)
            string.draw(at: NSPoint(x: x, y: point.y - size.height / 2), withAttributes: attributes)
        }

        let titleY = bounds.height - 29
        label("\(info.month)月", title, accent, at: NSPoint(x: 22, y: titleY), alignment: .left)
        label(lunarText, lunar, secondary, at: NSPoint(x: bounds.width - 23, y: titleY), alignment: .right)

        for (column, name) in Self.weekdays.enumerated() {
            label(name, weekday, secondary, at: NSPoint(x: columnX(column), y: bounds.height - 62))
        }
        for day in 1...info.dayCount {
            let point = center(for: day)
            let column = info.column(for: day)
            let weekend = column == 0 || column == 6
            let disc = NSRect(x: point.x - 15, y: point.y - 15, width: 30, height: 30)
            if day == info.today {
                let circle = NSBezierPath(ovalIn: disc)
                let top = NSColor(srgbRed: 1, green: 0.35, blue: 0.32, alpha: 1)
                let bottom = NSColor(srgbRed: 0.96, green: 0.15, blue: 0.19, alpha: 1)
                NSGradient(starting: bottom, ending: top)?.draw(in: circle, angle: 90)
                label(String(day), today, .white, at: point)
                continue
            }
            label(String(day), number, weekend && day != hoveredDay ? secondary : primary, at: point)
        }
    }
}
