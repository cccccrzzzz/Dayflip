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

    // A single, untinted system material handles the backdrop and accessibility settings.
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
    private let lunarLabel = NSTextField(labelWithString: "")
    private let todayMarker = NSBox()
    private let hoverMarker = NSBox()
    var lunarText: String { lunarLabel.stringValue }
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    var onDismiss: (() -> Void)?

    private static let columnWidth: CGFloat = 36
    private static let rowHeight: CGFloat = 34
    private static let firstRow: CGFloat = 94
    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    init(info: MonthCalendar) {
        self.info = info
        let height = 90 + CGFloat(info.rowCount) * Self.rowHeight
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: height))
        installCalendar()
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved],
            owner: self, userInfo: nil
        ))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("今天是\(info.year)年\(info.month)月\(info.today)日，农历\(info.lunarDate)")
    }

    // Text fields retain their semantic colors, allowing AppKit to adapt each
    // label to the glass, appearance, and contrast without redrawing a bitmap.
    private func installCalendar() {
        let month = NSTextField(labelWithString: "\(info.month)月")
        month.textColor = .systemRed
        month.font = .systemFont(ofSize: 20, weight: .semibold)
        month.sizeToFit()
        month.setFrameOrigin(NSPoint(x: 20, y: bounds.height - 29 - month.frame.height / 2))
        addSubview(month)

        lunarLabel.stringValue = info.lunarDate
        lunarLabel.alignment = .right
        lunarLabel.textColor = .secondaryLabelColor
        lunarLabel.font = .systemFont(ofSize: NSFont.systemFontSize)
        lunarLabel.sizeToFit()
        let labelHeight = lunarLabel.frame.height
        lunarLabel.frame = NSRect(x: 100, y: bounds.height - 29 - labelHeight / 2,
                                  width: bounds.width - 120, height: labelHeight)
        addSubview(lunarLabel)

        func marker(_ box: NSBox, size: NSSize) {
            box.boxType = .custom
            box.titlePosition = .noTitle
            box.borderWidth = 0
            box.fillColor = .systemRed
            box.frame.size = size
            box.cornerRadius = size.height / 2
            box.setAccessibilityElement(false)
            addSubview(box)
        }
        marker(todayMarker, size: NSSize(width: 30, height: 30))
        let today = center(for: info.today)
        todayMarker.setFrameOrigin(NSPoint(x: today.x - 15, y: today.y - 15))
        marker(hoverMarker, size: NSSize(width: 14, height: 2))
        hoverMarker.isHidden = true

        func label(_ text: String, font: NSFont, color: NSColor, at point: NSPoint) {
            let field = NSTextField(labelWithString: text)
            field.alignment = .center
            field.font = font
            field.textColor = color
            field.sizeToFit()
            let height = field.frame.height
            field.frame = NSRect(x: point.x - Self.columnWidth / 2, y: point.y - height / 2,
                                 width: Self.columnWidth, height: height)
            addSubview(field)
        }
        let weekdayFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        for (column, name) in Self.weekdays.enumerated() {
            label(name, font: weekdayFont, color: .secondaryLabelColor,
                  at: NSPoint(x: columnX(column), y: bounds.height - 62))
        }
        let regular = NSFont.systemFont(ofSize: 15, weight: .medium)
        let selected = NSFont.systemFont(ofSize: 15, weight: .semibold)
        for day in 1...info.dayCount {
            let column = info.column(for: day)
            let color: NSColor = column == 0 || column == 6 ? .secondaryLabelColor : .labelColor
            let isToday = day == info.today
            label(String(day), font: isToday ? selected : regular, color: isToday ? .white : color,
                  at: center(for: day))
        }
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

    // The calendar is a single passive hover target, including over its labels.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    private func highlight(_ day: Int?) {
        guard day != hoveredDay else { return }
        hoveredDay = day
        lunarLabel.stringValue = day.map { info.lunarDate(for: $0) } ?? info.lunarDate
        guard let day, day != info.today else {
            hoverMarker.isHidden = true
            return
        }
        let point = center(for: day)
        let target = NSPoint(x: point.x - hoverMarker.frame.width / 2, y: point.y - 13)
        let previous = hoverMarker.frame.origin
        if !hoverMarker.isHidden, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           hypot(previous.x - target.x, previous.y - target.y) < Self.columnWidth * 2 {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                hoverMarker.animator().setFrameOrigin(target)
            }
        } else {
            hoverMarker.setFrameOrigin(target)
        }
        hoverMarker.isHidden = false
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
}
