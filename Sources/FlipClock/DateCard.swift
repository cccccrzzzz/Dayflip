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
        contentView = calendarView
        setFrame(frame, display: false)
    }

    static func placement(size: NSSize, below button: NSRect, within screen: NSRect) -> NSRect {
        let x = min(max(screen.minX + 8, (button.midX - size.width / 2).rounded()),
                    screen.maxX - size.width - 8)
        return NSRect(origin: NSPoint(x: x, y: button.minY - size.height - 6), size: size)
    }
}

@MainActor
final class DateCardView: NSView {
    let info: MonthCalendar
    private(set) var hoveredDay: Int?
    private(set) var lunarText: String
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    var onDismiss: (() -> Void)?

    private static let columnWidth: CGFloat = 98 / 3
    private static let rowHeight: CGFloat = 32
    private static let firstRow: CGFloat = 85
    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    init(info: MonthCalendar) {
        self.info = info
        lunarText = info.lunarDate
        let height = 78 + CGFloat(info.rowCount) * Self.rowHeight
        super.init(frame: NSRect(x: 0, y: 0, width: 252, height: height))
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved],
            owner: self, userInfo: nil
        ))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("\(info.year)年\(info.month)月\(info.today)日，农历\(info.lunarDate)")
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

    override func updateLayer() {
        let scale = window?.backingScaleFactor ?? 1
        layer?.contentsScale = scale
        layer?.contents = image(scale: scale)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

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
        drawCalendar()
        return context.makeImage()
    }

    private func drawCalendar() {
        func gray(_ level: CGFloat) -> NSColor {
            NSColor(srgbRed: level, green: level, blue: level, alpha: 1)
        }
        let red = NSColor(srgbRed: 1, green: 0.255, blue: 0.25, alpha: 1)
        let textColor = gray(0.87)
        let secondary = gray(0.59)
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: 15, yRadius: 15)
        NSGradient(starting: gray(0.06), ending: gray(0.132))?.draw(in: edge, angle: 90)
        gray(0.26).setStroke()
        edge.lineWidth = 0.5
        edge.stroke()

        let header = NSFont.systemFont(ofSize: 16.5, weight: .semibold)
        let number = NSFont.systemFont(ofSize: 17, weight: .bold)
        @discardableResult
        func label(_ value: String, _ font: NSFont, _ color: NSColor, at point: NSPoint,
                   centered: Bool = true) -> CGFloat {
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let string = value as NSString
            let size = string.size(withAttributes: attributes)
            let x = centered ? point.x - size.width / 2 : point.x
            string.draw(at: NSPoint(x: x, y: point.y - size.height / 2), withAttributes: attributes)
            return x + size.width
        }

        let titleY = bounds.height - 22
        let monthEnd = label("\(info.month)月", header, red, at: NSPoint(x: 20, y: titleY), centered: false)
        let divider = (monthEnd + 8).rounded()
        gray(0.235).setFill()
        NSRect(x: divider, y: titleY - 8, width: 1, height: 16).fill()
        label(lunarText, header, secondary, at: NSPoint(x: divider + 8, y: titleY), centered: false)

        func color(_ column: Int) -> NSColor { column == 0 || column == 6 ? secondary : textColor }
        for (column, title) in Self.weekdays.enumerated() {
            label(title, header, color(column), at: NSPoint(x: columnX(column), y: bounds.height - 53))
        }
        for day in 1...info.dayCount {
            let point = center(for: day)
            if day == info.today {
                red.setFill()
                NSBezierPath(ovalIn: NSRect(x: point.x - 15, y: point.y - 15, width: 30, height: 30)).fill()
            } else if day == hoveredDay {
                red.setFill()
                NSRect(x: point.x - 11, y: point.y - 14, width: 22, height: 1.5).fill()
            }
            label(String(day), number, day == info.today ? .white : color(info.column(for: day)), at: point)
        }
    }
}
